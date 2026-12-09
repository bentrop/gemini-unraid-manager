<p align="center">
  <img src="assets/icon.png" alt="Gemini Unraid Manager" width="128" height="128">
</p>

<h1 align="center">Gemini Unraid Manager</h1>

[Antigravity CLI (`agy`)](https://antigravity.google) or [Gemini CLI (`gemini`)](https://github.com/google-gemini/gemini-cli) set up as an **Unraid administrator**, not as a coding tool: an always-on container that helps you manage your containers, storage, VMs, plugins, and configuration from **your browser or phone** ([antigravity.google.com](https://antigravity.google.com)), the **Unraid web console**, or **SSH**. Switch between `agy` (default) and `gemini` at any time via `AGENT_CLI=agy|gemini`. It is meant to ask before it acts; how much of that holds depends on you keeping approval prompts on and reading them.

Ported from [mygrexit/claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager).

> ⚠️ **For experienced Unraid users only. Careful: this app can do serious damage to your server if you don't know what you're doing.** It gives an AI model root-equivalent access to your server through the Docker socket. The defaults are conservative and there are guard rails, but none of them is a security boundary, and you are the one approving what the agent runs. If you would not be comfortable doing the same work yourself on the Unraid command line, this is not for you. Read [Security Model](#security-model) and the [Disclaimer](#disclaimer) before installing, and keep backups.

Unlike generic CLI containers, this one is built for Unraid: on every start it scans your storage pools (ZFS, btrfs, XFS, or parity array), containers, VMs, plugins, shares, and network and writes `/workspace/GEMINI.md` so the agent starts with a picture of *your* server and the rules for working on it.

## What This Is For

An **interactive admin assistant** that acts on your server with you in the loop — *"Plex won't start, find out why"*, *"the cache pool is filling up, what is taking the space?"*, *"set up a container for X so it shows in the Docker tab"*, *"why did the parity check slow down?"* — from your browser/phone via Remote Control, the Unraid web console, or SSH. The agent has the context (your pools, shares, containers, plugins) and the tools (`docker`, `logs`, `host zpool …`, `host virsh …`) to investigate and, after you confirm, fix things.

**What it is not:**

- *Not a monitoring or inventory tool.* The `GEMINI.md` scan exists so the agent knows your system; it is not a report for you.
- *Not an autonomous operator.* It is meant to be used with approval prompts on and a human reading them. Nothing here is designed for unattended changes.
- *Not a security boundary.* See [Security Model](#security-model): with the Docker socket mounted, the container is root-equivalent on the host. The guard rails lower the chance of an accident; they do not contain a determined attacker or a prompt-injected session.

## Features

- **Dual CLI support (`AGENT_CLI`)** — ships both Antigravity CLI (`AGENT_CLI=agy`, default for Google AI Pro/Ultra) and `@google/gemini-cli` (`AGENT_CLI=gemini` for `GEMINI_API_KEY`, Vertex AI, or Enterprise) in one image; both read `/workspace/GEMINI.md` and run behind the same `gemini-guard` safety rules
- **Remote Control out of the box** — enabled by default for `agy` (`REMOTE_CONTROL=true`); steer your Unraid session and approve prompts from any desktop or phone browser at [antigravity.google.com](https://antigravity.google.com) (installable as a mobile PWA with push notifications)
- **Effortless headless login** — captures the OAuth URL via `xdg-open` and displays a clean, unwrapped, clickable single-line URL in both Docker Logs and the Console before `tmux` attaches (and on demand via `gemini-login --url`)
- **Auto-discovery** — on every start, scans your Unraid server and writes `/workspace/GEMINI.md` with your storage topology, containers, VMs, plugins, User Scripts, mounts, and network config
- **Safe defaults** — boot drive read-only, no shares mounted, bridge networking. You opt in to more access
- **Defense in depth** — ships `toolPermission: "strict"` + permission lists for `agy`, `disableYoloMode` + split Policy Engine rules (`unraid-manager-security.toml` refreshed on start + user-editable `unraid-manager-allow.toml`) for `gemini`, and a dual-protocol `gemini-guard` hook (`PreToolUse` / `BeforeTool`) protecting both shell commands and file-write tools against catastrophic operations, guardrail self-tampering, and unprompted exfiltration
- **Persistent sessions** — `tmux` keeps the session alive across disconnects; the CLI restarts automatically if it exits and resumes the last conversation (`--continue` / `--resume`)
- **GUI-aware** — instructed to keep changes manageable through Unraid's web UI (dockerMan templates, Compose stacks, VM XML, persistence model)
- **Multi-filesystem** — detects ZFS pools, btrfs pools, XFS, and the classic Unraid parity array
- **Flexible auth** — sign in with a personal Google account (OAuth), a Google AI Studio `GEMINI_API_KEY`, or Google Cloud Vertex AI

## Quick Start

For the full step-by-step walkthrough (screenshots-level detail, auth options, and troubleshooting), see **[docs/getting-started.md](docs/getting-started.md)**.

### Option A: Unraid Compose Manager Plus (recommended)

1. In the Unraid web UI, go to **Docker** → scroll down to **Compose** → **Add New Stack** and name it `gemini-unraid-manager`.
2. Click the gear icon → **Edit Stack** → **Compose File**, and paste [compose.yaml](compose.yaml).
3. Review `AGENT_CLI` (`agy` default, or `gemini`), `TZ`, and the appdata paths (`/mnt/user/appdata/...` — adjust if your appdata lives on e.g. `/mnt/cache/appdata`).
4. Click **Save Changes**, then **Compose Up**.
5. Complete the one-time sign-in (below).

### Option B: Unraid Docker XML template

1. Pull `ghcr.io/bentrop/gemini-unraid-manager:beta` (or build locally) and load [unraid-template.xml](unraid-template.xml) via **Docker** → **Add Container**.
2. Review the mounts (boot drive read-only, no shares by default) and adjust the two appdata paths if yours is not `/mnt/user/appdata`, then click **Apply**.
3. Complete the one-time sign-in (below).

## Usage

### 1. First-time sign-in (once)

Skip this if you set `GEMINI_API_KEY` or Vertex AI variables.

1. In Unraid's **Docker** tab, click `gemini-unraid-manager` → **Console**.
2. Before `tmux` attaches, the plain terminal prints a **clean, single-line, clickable Google Sign-In URL** (the same URL is also written to **Docker → Logs**).
3. Open that URL in any browser, sign in with your Google account, and copy the authorization code.
4. Back in the Console, press **Enter** to attach straight to `agy`'s `authorization code...` prompt, paste the code (`Ctrl+Shift+V` or right-click → **Paste**), and press **Enter**.

Your credentials are saved in the persisted **Data** folder (`/root/.gemini/`) and survive restarts and image updates.

### 2. Connect day-to-day

Once signed in, use whichever interface is most convenient — they all steer the same persistent session:

- **Browser or phone (Remote Control, default with `AGENT_CLI=agy`):**
  Open **[https://antigravity.google.com](https://antigravity.google.com)** signed into the same Google account and pick `gemini-unraid-manager` in the instance switcher.
  - On mobile, add `antigravity.google.com` to your home screen as a **PWA** to receive push notifications whenever the agent asks to approve a command.
  - Note: Google's remote UI for `agy` sessions is `antigravity.google.com` (the consumer Gemini app does not connect to CLI sessions). Set `REMOTE_CONTROL=false` if you prefer local console/SSH only.
- **Unraid Web Console:**
  **Docker** tab → click `gemini-unraid-manager` → **Console**. You attach straight to the running `tmux` session.
  - **Detach without stopping the agent:** press `Ctrl-b`, release, then `d` (or just close the Console tab).
  - **Copy text in browser:** hold **Shift** while dragging (mouse mode is enabled in `tmux`).
  - **Scroll back:** mouse wheel, or `Ctrl-b` then `[` (`q` exits scrollback).
- **SSH from your computer:**
  ```bash
  ssh -t root@<unraid-ip> docker exec -it gemini-unraid-manager bash
  ```
- **One-word Unraid host shortcut (`gemini-unraid`):** see [A host command](#a-host-command) below.

### 3. Example prompts & how approvals work

The agent already has your server layout from `/workspace/GEMINI.md`. Try asking:

- *"What do you know about this server?"*
- *"Plex won't start — check its logs and config and tell me why."*
- *"My cache pool is at 90%; what's taking up the space?"*
- *"Check ZFS pool health, recent scrubs, and SMART status."*
- *"Help me add a new Compose stack for Immich."*

**What happens when it runs a tool:**

1. **Read-only inspection** (`docker ps`, `logs <container>`, `host zpool status`, `df`, `ls`, …) is pre-allowed so investigations stay fast.
2. **Modifying or risky actions** (restarting/removing containers, network tools like `curl`/`ssh`, inline `node`/`python`, `zfs destroy`, writes to a rw `/host/boot`, compound commands) **pause and ask for your approval**, with a `gemini-guard:` explanation for high-risk actions.
3. **Catastrophic operations** (`mkfs`, `wipefs`, `shred`, `dd` to block devices, `zpool destroy`, `rm -rf` on mount roots) and **guardrail self-tampering** are **blocked outright**.

### 4. Useful commands (from a detached shell)

Press `Ctrl-b` then `d` inside the Console to drop to a container shell while the agent stays running:

| Command | What it does |
|---|---|
| `tmux attach -t main` | Re-attach to the running agent session |
| `gemini-login --status` | Check current authentication state |
| `gemini-login --url` | Print any pending OAuth login URL cleanly on one line |
| `gemini-login` | Clear cached credentials and restart the session to re-authenticate |
| `logs <container> [-n 200]` | View sanitized container logs (ANSI/control chars stripped) |
| `host <command>` | Run a command on the Unraid host via the helper container |
| `boot-mode` | Show whether `/host/boot` is `ro`, `rw`, or `none` |
| `/usr/local/bin/generate-gemini-md.sh` | Re-scan the host and refresh `/workspace/GEMINI.md` without restarting |

Inside `agy` itself, you can also use built-in slash commands such as `/plan`, `/goal`, `/login`, `/logout`, and `/clear`.

### 5. Updating the container

- **Compose Manager Plus:** Click **Update Stack** (or **Compose Pull** followed by **Compose Up**). Simply clicking *Compose Up* alone reuses the already-pulled `:beta` image.
- **Unraid XML template:** **Docker** tab → click **Force Update** (or **Apply Update** when available).

Your login, conversation history, and everything under `## Custom` in `/workspace/GEMINI.md` live in appdata and survive updates.

### A host command

Optional shortcut so you can type `gemini-unraid` in any Unraid terminal. Run once as root on Unraid:

```bash
cat >> /boot/config/go <<'EOF'
# gemini-unraid: attach to the Gemini Unraid Manager session
printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
chmod +x /usr/local/bin/gemini-unraid
EOF
printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
chmod +x /usr/local/bin/gemini-unraid
```

## Choosing a CLI (`AGENT_CLI`)

Both CLIs are installed in the image and share `/workspace/GEMINI.md`, `host`, `logs`, and `gemini-guard`. Pick one with `AGENT_CLI=agy` (default) or `AGENT_CLI=gemini` (switch at any time without rebuilding):

| | `AGENT_CLI=agy` (default) | `AGENT_CLI=gemini` |
|---|---|---|
| **CLI** | [Antigravity CLI](https://antigravity.google) (`agy`, native binary) | [Gemini CLI](https://github.com/google-gemini/gemini-cli) (`@google/gemini-cli`, Apache 2.0) |
| **Best for** | **Google AI Pro / Ultra** consumer subscriptions & API keys | `GEMINI_API_KEY` (AI Studio), **Vertex AI**, or **Enterprise Code Assist** |
| **Remote Control** | Automatic (`REMOTE_CONTROL=true` → `antigravity.google.com`) | Not supported (use Console / SSH) |
| **Config** | `~/.gemini/antigravity-cli/settings.json` + `~/.gemini/config/hooks.json` | `~/.gemini/settings.json` + `~/.gemini/policies/` |
| **Approval baseline** | `toolPermission: "strict"` | `--approval-mode default`, `security.disableYoloMode: true` |
| **Guard hook** | `PreToolUse` (`decision: "deny"` / `decision: "force_ask"`) | `BeforeTool` (`exit 2` block / `decision: "ask"`) |
| **Session resume** | `--continue` | `--resume` |
| **Highlights** | Consumer Google Sign-In, Remote Control + mobile PWA, `/plan`, `/goal`, `force_ask` | Open-source, TOML Policy Engine, `web_fetch` / compound-command rules |

## How It Works

The container uses the Docker socket to manage containers and to run host-level commands (like `zpool status` or `virsh list`) through a `host` wrapper. `host <command>` starts a short-lived privileged helper container (`alpine`) that enters the host's namespaces and runs the command there. The main container itself does **not** need privileged mode.

On every start, a discovery script scans the host and generates `/workspace/GEMINI.md` with:
- System info (Unraid version, CPU, RAM)
- Storage topology (pools, datasets, array state, shares, encrypted datasets)
- Running containers and their status
- VMs with their state, plugins, User Scripts (name, description, schedule), host network interfaces
- Which paths are mounted and whether they're read-only or read-write
- Whether the container runs in host or bridge networking, and what that means

Both Antigravity CLI and Gemini CLI read `/workspace/GEMINI.md` at session start. The scan is a snapshot from container start; the agent is instructed to use live commands for current state.

## Security Model

**The Docker socket is equivalent to root access on the host.** Any container with the socket can start a privileged container that reaches the entire filesystem, all processes, and all data — regardless of what mounts this template configures.

The mount restrictions below are **behavioral guardrails**: they control what the agent naturally discovers and works with. They are not security boundaries.

## Access Control

| Mount | Default | What it enables |
|---|---|---|
| Docker socket | mounted (rw) | Container management, host command execution |
| `/host/boot` | **read-only** | View Unraid config, plugins, templates. The flash drive is read-only in the container by the mount, and for `host …` commands because they run with `/boot` remounted read-only in their own mount namespace |
| `/host/boot` (rw) | opt-in | Modify config, install plugins, edit templates; shell commands and file-write edits touching the flash drive ask you first, with a reason |
| `/appdata` | not mounted | Inspect other containers' configs and logs |
| Any share | not mounted | Add it in `compose.yaml` (`volumes:`) or via *Add another Path* in the XML template (any container path outside `/root`, read-only unless changes are needed) |
| Host networking | off (bridge) | Only needed if something must reach this container directly; outbound SSH to VMs and LAN hosts works in bridge mode |

### Defense in Depth

1. **Approval prompts & policies** — `agy` ships `~/.gemini/antigravity-cli/settings.json` with `toolPermission: "strict"`, read-only `permissions.allow`, and outermost `permissions.deny`. `gemini` starts with `--approval-mode default`, disables YOLO mode (`security.disableYoloMode: true`), refreshes `~/.gemini/policies/unraid-manager-security.toml` on every start (outermost denies, `web_fetch` set to `ask_user`, and a high-priority `ask_user` rule on compound shell operators `;`, `&&`, `||`, `$(...)`, backticks, newlines, and `>` redirections so allowlisted prefixes cannot be chained), and seeds a user-editable read-only allowlist in `~/.gemini/policies/unraid-manager-allow.toml`.
2. **Guard hook (`gemini-guard`)** — dual-protocol hook registered for both `agy` (`~/.gemini/config/hooks.json` `PreToolUse` on `run_command|write_file|edit_file|write_to_file|replace_file_content|multi_replace_file_content`) and `gemini` (`~/.gemini/settings.json` `hooks.BeforeTool` on `run_shell_command|write_file|replace`). Inspects the *entire* command string and canonicalized (`realpath -m`) file-write target paths before execution, and fails closed on unparsable input:
   - **Block tier (`decision: "deny"` / `exit 2`):** `mkfs`, `wipefs`, `shred`, writing to a block device (`dd`, `cp`, `tee`, `>` redirection), `sgdisk --zap`, `zpool destroy`/`labelclear`, `rm` on mount roots (`/`, `/mnt/*`, `/mnt/*/appdata`, `/boot`, `/host/boot`, `/appdata`), and file-write attempts targeting the container's own security guardrail files (`~/.gemini/settings.json`, `~/.gemini/policies/*`, `~/.gemini/config/hooks.json`, `~/.gemini/antigravity-cli/settings.json`, workspace `.agents/hooks.json` / `.agent/` / `_agents/` / `_agent/`, `/usr/local/bin/gemini-guard`, `/etc/bash.bashrc`).
   - **Ask tier (`decision: "force_ask"` / `decision: "ask"`):** downloads piped to a shell, base64 piped to a shell, shell commands modifying guardrail configs, inline code/package runners (`node -e`/`--eval`/`-p`/`--print`, `npx`, `npm install/exec/run`, `python -c`), network tools (`curl`, `wget`, `ssh`, `scp`, …), containers started with host-level access, shell or file-write edits touching the flash drive when mounted rw, remounts/namespace changes, host service restarts, host daemons (`crontab`, `at`, `batch`, `emcmd`), `docker rm`/`prune`, `zfs destroy`/`rollback`.
3. **GEMINI.md rules** — behavioral instructions loaded on every start.

### Prompt injection

- Sessions start in `strict` (`agy`) or `default` (`gemini`) approval mode, so proposed commands are shown to you before running. **Reading that prompt is the real control.**
- `gemini-guard`'s ask tier forces interactive approval with a reason for high-risk commands, and blocks file-write tampering with the guardrails themselves.
- `logs <container>` reads container logs with terminal escape codes, carriage returns, and Unicode bidi/zero-width characters stripped and frames output as untrusted data.

## Customizing GEMINI.md

The `## Custom` section at the bottom of `/workspace/GEMINI.md` is yours. Add server-specific instructions, naming conventions, or preferred workflows there — the discovery script preserves this section across restarts.

## Environment Variables

| Variable | Default | Description |
|---|---|---|
| `AGENT_CLI` | `agy` | Which CLI runs in tmux: `agy` (Antigravity CLI, default) or `gemini` (`@google/gemini-cli`) |
| `REMOTE_CONTROL` | `true` | Start Antigravity Remote Control automatically (`--remote-control`, `https://antigravity.google.com`). Applies to `AGENT_CLI=agy` |
| `TZ` | `UTC` | Timezone (e.g. `Europe/Berlin`, `America/New_York`) |
| `TMUX_SESSION` | `main` | `tmux` session name |
| `CONTINUE` | `true` | Resume last session on start (`--continue` for `agy`, `--resume` for `gemini`) |
| `GEMINI_LANG` | *(empty)* | Response language (e.g. `de`, `fr`, `es`). Empty = English |
| `GEMINI_MODEL` | *(empty)* | Optional. Override model (e.g. `gemini-2.5-pro`). Empty = CLI default |
| `GEMINI_API_KEY` | *(empty)* | Optional. Bill usage to a Google AI Studio API key instead of OAuth login |
| `GOOGLE_GENAI_USE_VERTEXAI` | *(empty)* | Optional. Set to `true` to use Google Cloud Vertex AI |
| `GOOGLE_CLOUD_PROJECT` | *(empty)* | Optional. GCP project ID for Vertex AI |
| `GOOGLE_CLOUD_LOCATION` | *(empty)* | Optional. GCP region for Vertex AI (e.g. `us-central1`, `europe-west4`, `global`) |
| `GOOGLE_API_KEY` | *(empty)* | Optional. Vertex AI Express Mode / Google API key |
| `HOST_HELPER_IMAGE` | `alpine:3.21` | Image for the helper container behind `host`. Pulled on start |

## Building and Testing Locally

The image is `node:22-bookworm-slim` plus Antigravity CLI (`agy`), `@google/gemini-cli`, the Docker CLI, `tmux`, `git`, `ssh`, `ripgrep`, and `jq`. Because Node.js is present in the runtime image, MCP servers launched via `npx` also work inside this container. Both CLIs default to `latest` at build time; pin either via `--build-arg GEMINI_CLI_VERSION=<ver>` and/or `--build-arg AGY_VERSION=<ver>`.

```bash
# On the Unraid terminal. Uses the appdata location configured under Settings → Docker.
APPDATA=$(sed -n 's/^DOCKER_APP_CONFIG_PATH="\(.*\)"$/\1/p' /boot/config/docker.cfg)
APPDATA=${APPDATA%/}; APPDATA=${APPDATA:-/mnt/user/appdata}
cd "$APPDATA" && git clone https://github.com/bentrop/gemini-unraid-manager.git gemini-unraid-manager-src
docker build -t gemini-unraid-manager:local gemini-unraid-manager-src

# If using the XML template instead of Compose Manager Plus, point it at the local image:
sed 's#<Repository>.*</Repository>#<Repository>gemini-unraid-manager:local</Repository>#' \
  gemini-unraid-manager-src/unraid-template.xml \
  > /boot/config/plugins/dockerMan/templates-user/my-gemini-unraid-manager.xml

# Scanner and guard tests run without Docker or Unraid:
bash tests/run.sh
shellcheck -s bash entrypoint.sh generate-gemini-md.sh host boot-mode logs gemini-guard gemini-session gemini-settings-merge gemini-login xdg-open bashrc tests/run.sh
```

## Disclaimer

**This tool gives an AI model access to your Unraid server.** You are responsible for what the agent does on your system. Review every action before confirming and keep backups. This project is not affiliated with or endorsed by Lime Technology (Unraid) or Google.

Provided as-is under the [MIT license](LICENSE), without warranty of any kind.

## Credits

Based on [claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager) by mygrexit.

## License

[MIT](LICENSE)
