# Gemini Unraid Manager

[Gemini CLI](https://github.com/google-gemini/gemini-cli) or [Antigravity CLI (`agy`)](https://antigravity.google) set up as an **Unraid
administrator**, not as a coding tool: an always-on container in which Gemini
manages your containers, storage, VMs, plugins and configuration. Switch
between `gemini` and `agy` at any time via `AGENT_CLI=gemini|agy`. It is meant
to ask you before it acts; how much of that holds depends on you keeping the
approval prompts on and reading them.

Ported from [mygrexit/claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager).

> ⚠️ **For experienced Unraid users only. Careful: this app can do serious
> damage to your server if you don't know what you're doing.** It gives an AI
> model root-equivalent access to your server through the Docker socket. The
> defaults are conservative and there are guard rails, but none of them is a
> security boundary, and you are the one approving what Gemini runs. If you
> would not be comfortable doing the same work yourself on the Unraid command
> line, this is not for you. Read [Security Model](#security-model) and the
> [Disclaimer](#disclaimer) before installing, and keep backups.

Unlike generic Gemini CLI containers, this one is set up for Unraid: on every start it scans your storage pools (ZFS, btrfs, XFS, or parity array), containers, VMs, plugins, shares, and network and writes a `GEMINI.md` so Gemini starts with a picture of *your* server and the rules for working on it.

## What This Is For

An **interactive admin assistant** that acts on your server, with you in the
loop: "Plex won't start, find out why", "the cache pool is filling up, what is
taking the space", "set up a container for X so it shows in the Docker tab",
"why did the parity check slow down" — from the Unraid web console or over SSH.
Gemini has the context (your pools, shares, containers, plugins) and the tools
(`docker`, `host zpool …`, `host virsh …`) to investigate and, after you
confirm, to fix things.

**What it is not:**

- *Not a monitoring or inventory tool.* The `GEMINI.md` scan exists so Gemini
  knows your system; it is not a report for you.
- *Not an autonomous operator.* It is meant to be used with approval prompts
  on and a human reading them. Nothing here is designed for unattended
  changes.
- *Not a security boundary.* See [Security Model](#security-model): with the
  Docker socket mounted, the container is root-equivalent on the host. The
  guard rails lower the chance of an accident; they do not contain a
  determined attacker or a prompt-injected session.

## Features

- **Dual CLI support (`AGENT_CLI`)** — ships both `@google/gemini-cli` (`AGENT_CLI=gemini`, default) and Antigravity CLI (`AGENT_CLI=agy`) in one image; both read `/workspace/GEMINI.md` and run behind the same `gemini-guard` safety rules
- **Auto-discovery** — on every start, scans your Unraid server and writes a `GEMINI.md` with your storage topology, containers, VMs, plugins, User Scripts and network config
- **Safe defaults** — boot drive read-only, no shares mounted, bridge networking. The user opts in to more access
- **Defense in depth** — ships `disableYoloMode` + split Policy Engine rules (`unraid-manager-security.toml` refreshed on start + user-editable `unraid-manager-allow.toml`) for `gemini`, `toolPermission: "strict"` + permission lists for `agy`, and a dual-protocol `gemini-guard` hook (`BeforeTool` / `PreToolUse`) that protects both shell commands and file-write tools against catastrophic operations, guardrail self-tampering, and unprompted exfiltration
- **Persistent sessions** — tmux keeps the session alive across disconnects; Gemini is restarted if it exits; `--resume` resumes the last session
- **GUI-aware** — Gemini is instructed to create dockerMan templates for new containers, respect Unraid's persistence model, and keep changes manageable through the web UI
- **Multi-filesystem** — detects ZFS pools, btrfs pools, XFS, and the classic Unraid parity array
- **Flexible auth** — sign in with a Google account (OAuth), a Google AI Studio `GEMINI_API_KEY`, or Vertex AI

## Quick Start

Step by step, including Compose Manager Plus, Unraid XML template, console, and login:
**[docs/getting-started.md](docs/getting-started.md)**.

### Option A: Unraid Compose Manager Plus (recommended if you use Compose)

1. In the Unraid web UI, go to **Docker** → scroll down to **Compose** → **Add New Stack** and name it `gemini-unraid-manager`.
2. Click the gear icon → **Edit Stack** → **Compose File**, and paste [compose.yaml](compose.yaml).
3. Review `AGENT_CLI` (`gemini` or `agy`), `TZ`, and the appdata paths (`/mnt/user/appdata/...` — change if your appdata lives on e.g. `/mnt/cache/appdata`).
4. Click **Save Changes**, then **Compose Up**.
5. Click the container icon in the Docker tab → **Console** to complete Google sign-in once (or set `GEMINI_API_KEY` / Vertex AI variables in `compose.yaml`).

### Option B: Unraid Docker XML template

1. Build locally or pull `ghcr.io/bentrop/gemini-unraid-manager:beta` and load `unraid-template.xml` into Unraid.
2. Review the mounts (boot drive read-only, no shares by default) and apply.
   Adjust the two appdata paths if your appdata does not live at `/mnt/user/appdata`.
3. Docker tab → click the container → **Console** and complete the Google OAuth login once (or set `GEMINI_API_KEY` in the template).
4. Optional, recommended: add a `gemini-unraid` host command in `/boot/config/go` (see [A host command](#a-host-command)).

## How It Works

The container uses the Docker socket to manage containers and to run host-level commands (like `zpool status` or `virsh list`) through a `host` wrapper. `host <command>` starts a short-lived privileged helper container (`alpine`) that enters the host's namespaces and runs the command there. The main container itself does **not** need privileged mode.

On every start, a discovery script scans the host and generates a `GEMINI.md` in `/workspace` with:
- System info (Unraid version, CPU, RAM)
- Storage topology (pools, datasets, array state, shares, encrypted datasets)
- Running containers and their status
- VMs with their state, plugins, User Scripts (name, description, schedule), host network interfaces
- Which paths are mounted and whether they're read-only or read-write
- Whether the container runs in host or bridge networking, and what that means

Gemini CLI reads `GEMINI.md` at the start of a session and works from it. The scan is a snapshot from container start; Gemini is told to use live commands for the current state.

## Security Model

**The Docker socket is equivalent to root access on the host.** Any container
with the socket can start a privileged container that reaches the entire
filesystem, all processes, and all data — regardless of what mounts this
template configures.

The mount restrictions below are **behavioral guardrails**: they control what
Gemini naturally discovers and works with. They are not security boundaries.

## Access Control

| Mount | Default | What it enables |
|-------|---------|----------------|
| Docker socket | mounted (rw) | Container management, host command execution |
| `/host/boot` | **read-only** | View Unraid config, plugins, templates. The flash drive is read-only in the container by the mount, and for `host …` commands because they run with `/boot` remounted read-only in their own mount namespace |
| `/host/boot` (rw) | opt-in | Modify config, install plugins, edit templates; commands that touch the flash drive ask you first, with a reason |
| `/appdata` | not mounted | Inspect other containers' configs and logs |
| Any share | not mounted | Add it with *Add another Path* in the template (any container path outside `/root`, read-only unless Gemini should change files) |
| Host networking | off (bridge) | Only needed if something must reach this container directly; outbound SSH to VMs and LAN hosts works in bridge mode |

### Defense in Depth

1. **Approval prompts & policies** — `gemini` starts with `--approval-mode default`, disables YOLO mode (`security.disableYoloMode: true`), refreshes `~/.gemini/policies/unraid-manager-security.toml` on every start (outermost denies, `web_fetch` set to `ask_user`, and a high-priority `ask_user` rule on compound shell operators `;`, `&&`, `||`, `$(...)`, backticks so allowlisted prefixes cannot be chained), and seeds a user-editable read-only allowlist in `~/.gemini/policies/unraid-manager-allow.toml`. `agy` ships `~/.gemini/antigravity-cli/settings.json` with `toolPermission: "strict"`, read-only `permissions.allow`, and outermost `permissions.deny`.
2. **Guard hook (`gemini-guard`)** — dual-protocol hook registered for both `gemini` (`~/.gemini/settings.json` `hooks.BeforeTool` on `run_shell_command|write_file|replace`) and `agy` (`~/.gemini/config/hooks.json` `PreToolUse` on `run_command|write_file|edit_file`). Inspects the *entire* command string and file-write target paths before execution:
   - **Block tier (`exit 2` / `decision: "deny"`):** `mkfs`, `wipefs`, `shred`, writing to a block device (`dd`, `cp`, `tee`, `>` redirection), `sgdisk --zap`, `zpool destroy`/`labelclear`, `rm` on mount roots (`/`, `/mnt/*`, `/mnt/*/appdata`, `/boot`, `/host/boot`, `/appdata`), and file-write attempts targeting the container's own security guardrail files (`~/.gemini/settings.json`, `~/.gemini/policies/*`, `~/.gemini/config/hooks.json`, `~/.gemini/antigravity-cli/settings.json`, `/usr/local/bin/gemini-guard`, `/etc/bash.bashrc`).
   - **Ask tier (`decision: "ask"` / `decision: "force_ask"`):** downloads piped to a shell, base64 piped to a shell, shell commands modifying guardrail configs, inline code/package runners (`node -e`, `npx`, `npm install/exec/run`, `python -c`), network tools (`curl`, `wget`, `ssh`, `scp`, …), containers started with host-level access, shell or file-write edits touching the flash drive when mounted rw, remounts/namespace changes, host service restarts, host daemons (`crontab`, `at`, `batch`, `emcmd`), `docker rm`/`prune`, `zfs destroy`/`rollback`.
3. **GEMINI.md rules** — behavioral instructions loaded on every start.

### Prompt injection

- Sessions start in `default` approval mode, so proposed commands are shown to you before running. **Reading that prompt is the real control.**
- `gemini-guard`'s ask tier forces interactive approval with a reason for high-risk commands.
- `logs <container>` reads container logs with terminal escape codes stripped and frames output as untrusted data.

## Attaching to the Session

1. **Unraid web UI:** Docker tab → click the container → **Console**. The shell attaches to the Gemini session automatically.
2. **SSH from your computer:**
   ```bash
   ssh -t root@<unraid-ip> docker exec -it gemini-unraid-manager bash
   ```
3. **A host command** (`gemini-unraid`), see below.

### A host command

Run this once in the Unraid terminal as root:

```bash
cat >> /boot/config/go <<'EOF'
# gemini-unraid: attach to the Gemini Unraid Manager session
printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
chmod +x /usr/local/bin/gemini-unraid
EOF
printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
chmod +x /usr/local/bin/gemini-unraid
```

`Ctrl-b` then `d` detaches and leaves Gemini running; closing the window does the same. From the detached shell, `tmux attach -t main` goes back in.

## Customizing GEMINI.md

The `## Custom` section at the bottom of `/workspace/GEMINI.md` is yours. Add server-specific instructions, safety overrides, or preferred workflows there — the discovery script preserves this section across restarts.

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `AGENT_CLI` | `gemini` | Which CLI runs in tmux: `gemini` (`@google/gemini-cli`) or `agy` (Antigravity CLI) |
| `TZ` | `UTC` | Timezone |
| `TMUX_SESSION` | `main` | tmux session name |
| `CONTINUE` | `true` | Resume last session on start (`--resume` for `gemini`, `--continue` for `agy`) |
| `GEMINI_LANG` | *(empty)* | Response language (e.g. `de`, `fr`, `es`). Empty = English |
| `GEMINI_MODEL` | *(empty)* | Optional. Override Gemini model (e.g. `gemini-2.5-pro`) |
| `GEMINI_API_KEY` | *(empty)* | Optional. Bill usage to a Google AI Studio API key instead of OAuth login |
| `GOOGLE_GENAI_USE_VERTEXAI` | *(empty)* | Optional. Set to `true` to use Google Cloud Vertex AI |
| `GOOGLE_CLOUD_PROJECT` | *(empty)* | Optional. GCP project ID for Vertex AI |
| `GOOGLE_CLOUD_LOCATION` | *(empty)* | Optional. GCP region for Vertex AI (e.g. `us-central1`, `europe-west4`, `global`) |
| `GOOGLE_API_KEY` | *(empty)* | Optional. Vertex AI Express Mode / Google API key |
| `HOST_HELPER_IMAGE` | `alpine:3.21` | Image for the helper container behind `host`. Pulled on start |

## Building and Testing Locally

The image is `node:22-bookworm-slim` plus `@google/gemini-cli`, Antigravity CLI (`agy`), the Docker CLI, tmux, git, ssh, ripgrep, and jq. Because Node.js is present in the runtime image, MCP servers launched via `npx` also work inside this container. Both CLIs default to `latest` at build time; you can pin either one via `--build-arg GEMINI_CLI_VERSION=<ver>` and/or `--build-arg AGY_VERSION=<ver>`.

```bash
# On the Unraid terminal. Uses the appdata location configured under Settings → Docker.
APPDATA=$(sed -n 's/^DOCKER_APP_CONFIG_PATH="\(.*\)"$/\1/p' /boot/config/docker.cfg)
APPDATA=${APPDATA%/}; APPDATA=${APPDATA:-/mnt/user/appdata}
cd "$APPDATA" && git clone https://github.com/bentrop/gemini-unraid-manager.git gemini-unraid-manager-src
docker build -t gemini-unraid-manager:local gemini-unraid-manager-src
# Point the template at the local image instead of GHCR:
sed 's#<Repository>.*</Repository>#<Repository>gemini-unraid-manager:local</Repository>#' \
  gemini-unraid-manager-src/unraid-template.xml \
  > /boot/config/plugins/dockerMan/templates-user/my-gemini-unraid-manager.xml

# Scanner and guard tests run without Docker or Unraid:
bash tests/run.sh
shellcheck -s bash entrypoint.sh generate-gemini-md.sh host boot-mode logs gemini-guard gemini-session gemini-settings-merge gemini-login bashrc tests/run.sh
```

## Disclaimer

**This tool gives an AI model access to your Unraid server.** You are responsible for what Gemini does on your system. Review every action before confirming and keep backups. This project is not affiliated with or endorsed by Lime Technology (Unraid) or Google.

Provided as-is under the [MIT license](LICENSE), without warranty of any kind.

## Credits

Based on [claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager) by mygrexit.

## License

[MIT](LICENSE)
