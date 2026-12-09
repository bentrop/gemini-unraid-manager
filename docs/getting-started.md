# Getting Started

A step-by-step walk from an empty Docker tab to a working Antigravity CLI (`agy`) or Gemini CLI (`gemini`) session on your Unraid server — including first-time sign-in, Remote Control from your browser or phone, and day-to-day usage. Read the [README](../README.md) first for what this is and what it is not; this page covers the how.

## 1. What you need

- Unraid 7.x with Docker enabled.
- One of:
  - A **Google account** (recommended with default `AGENT_CLI=agy`, works with personal Google AI Pro / Ultra subscriptions),
  - A **Google AI Studio API key** (`GEMINI_API_KEY`), or
  - **Google Cloud Vertex AI** credentials.
- A browser on any device for the one-time OAuth sign-in (if not using an API key), and access to the Unraid web UI.
- The willingness to read what the agent proposes before you approve it. If you would not do the same work yourself on the command line, stop here.

## 2. Install on Unraid

### Option A: Unraid Compose Manager Plus (recommended)

If you use the **Docker Compose Manager** / **Compose Manager Plus** plugin on Unraid:

1. Open the Unraid web UI → **Docker** tab → scroll to the **Compose** section → click **Add New Stack**.
2. Name the stack `gemini-unraid-manager` and click **OK**.
3. Click the gear icon next to the stack → **Edit Stack** → **Compose File**.
4. Paste the contents of [`compose.yaml`](../compose.yaml) into the editor.
5. Check the settings before saving:
   - **`AGENT_CLI`**: `agy` (default — supports **Google AI Pro/Ultra** consumer sign-in and automatic **Remote Control**) or `gemini` (`@google/gemini-cli` — for `GEMINI_API_KEY`, Vertex AI, or Enterprise Code Assist).
   - **`REMOTE_CONTROL`**: `"true"` (default) starts Antigravity Remote Control automatically when `AGENT_CLI=agy`. Set to `"false"` if you only want Console/SSH access.
   - **Volume paths**: change `/mnt/user/appdata/gemini-unraid-manager/...` if your appdata share lives on a specific pool (e.g. `/mnt/cache/appdata/...`). Touching a non-existent path under `/mnt/user` causes Unraid to create a new share.
   - **`TZ` / `GEMINI_LANG`**: set your timezone (e.g. `Europe/Berlin`) and optional response language (`de`, `fr`, `es`, …).
   - **Auth**: leave API key / Vertex AI variables commented out to sign in with your Google account via OAuth, or uncomment `GEMINI_API_KEY` / Vertex AI variables to skip OAuth.
   - **Building locally instead of GHCR**: clone the repo into appdata (e.g. `/mnt/user/appdata/gemini-unraid-manager-src`), comment out `image:` (or keep a local tag), and uncomment the `build:` block in `compose.yaml`.
6. Click **Save Changes**, then click **Compose Up**.

The `net.unraid.docker.*` labels in `compose.yaml` automatically wire up the container icon and `bash` Console button in Unraid's Docker tab.

### Option B: Unraid Docker XML template

Pull `ghcr.io/bentrop/gemini-unraid-manager:beta` (or build locally — see [README](../README.md#building-and-testing-locally)) and load [`unraid-template.xml`](../unraid-template.xml) into Unraid's Docker tab (**Add Container**).

Settings worth checking; leave everything else at its default:

| Field | What to do |
|---|---|
| **Agent CLI** | Choose `agy` (default — Google AI Pro/Ultra + Remote Control) or `gemini` (`@google/gemini-cli` — API key / Vertex AI / Enterprise). Both share `GEMINI.md` and `gemini-guard`. |
| **Remote Control** | Leave `true` to control `agy` from `https://antigravity.google.com` on desktop or phone, or set `false` to disable. |
| **Data** and **Workspace** | Default is `/mnt/user/appdata/gemini-unraid-manager/...`. If your appdata share lives somewhere else (for example `/mnt/cache/appdata`), change both paths now. |
| **Timezone** | Your timezone, e.g. `Europe/Berlin`. |
| **Language** | Leave empty for English, or `de`, `fr`, … for answers in that language. |
| **Gemini API Key** | Leave empty if you will log in with your Google account (OAuth). Fill it to use a Google AI Studio API key instead (or configure Vertex AI under Advanced). |
| **Unraid Boot Config** | Leave read-only for now. |

Do **not** enable Privileged. It is not needed; host commands run through a short-lived helper container.

## 3. Check the startup log

Wait until the Docker tab shows `gemini-unraid-manager` as started, then click the container icon → **Logs**. You should see:

```text
GEMINI.md generated at /workspace/GEMINI.md
Gemini Unraid Manager is running (CLI: agy).
  Attach: docker exec -it gemini-unraid-manager tmux attach -t main
  Remote: https://antigravity.google.com (select 'gemini-unraid-manager' in the instance switcher)
  Login: Antigravity CLI (agy) — open Console to complete Google sign-in once (or set GEMINI_API_KEY).
```

## 4. First-time sign-in

If you set `GEMINI_API_KEY` or Vertex AI variables, you are already authenticated and can jump straight to [step 5](#5-connect-and-use-it-day-to-day).

Otherwise, complete Google Sign-In once through the Console (you need to do this before Remote Control can connect):

1. Open the container **Console** (Docker tab → click `gemini-unraid-manager` → **Console**).
2. Because `agy` is waiting on the sign-in screen, the plain terminal displays a **clean, unwrapped, clickable single-line URL** *before* `tmux` takes over (the exact same single-line URL is also printed in **Docker → Logs**, and can be printed anytime from a detached shell with `gemini-login --url`).
3. Click or copy that URL into your browser, sign in with your Google account, and copy the authorization code shown at the end.
4. Back in the Console, press **Enter** to attach straight to `agy`'s `authorization code...` prompt, paste the code (`Ctrl+Shift+V` or right-click → **Paste**), and press **Enter**.

Credentials are stored in the persisted **Data** folder (`/root/.gemini/`) and survive container restarts and image updates.

To check auth status or re-authenticate later:
- Detach with `Ctrl-b` `d` and run `gemini-login --status` (or `gemini-login --url` if a sign-in URL is pending).
- Inside **`agy`**: run `/logout` or `/login` (or detach and run `gemini-login` to restart the session).
- For **`gemini`**: set `GEMINI_API_KEY` / Vertex AI variables, or detach and run `gemini-login` to clear cached OAuth credentials and restart the session.

## 5. Connect and use it day-to-day

The active CLI (`agy` or `gemini`) runs inside a persistent `tmux` session in the container. You can switch freely between any of these access methods — they all talk to the same running session:

### Browser or phone — Remote Control (default with `AGENT_CLI=agy`)

1. Open **[https://antigravity.google.com](https://antigravity.google.com)** in any desktop or mobile browser signed into the same Google account you used in step 4.
2. Select **`gemini-unraid-manager`** from the instance switcher.
3. **Mobile PWA tip:** On iOS Safari or Android Chrome, add `antigravity.google.com` to your home screen to install it as an app with push notifications whenever the agent asks to approve a command.

> **Note:** Google's client for steering remote `agy` sessions is the web app at `https://antigravity.google.com` (the consumer Gemini mobile/web app does not connect to CLI agents). Set `REMOTE_CONTROL=false` if you want to disable Remote Control.

### Unraid Web Console

- **Docker** tab → click `gemini-unraid-manager` → **Console**. The shell attaches to `tmux` automatically.
- **Detach without stopping the agent:** press `Ctrl-b`, release, then `d`. You drop to a regular container shell (`tmux attach -t main` re-attaches; `exit` closes the window). Simply closing the Console tab also leaves the agent running.
- **Copy text in the Console:** `tmux` enables mouse support, so plain dragging selects inside `tmux` instead of your browser. Hold **Shift** while dragging to select and copy text with your browser.
- **Scroll history:** use the mouse wheel, or press `Ctrl-b` then `[` (`q` exits scrollback).

### SSH or a one-word Unraid host command

- **From your computer over SSH:**
  ```bash
  ssh -t root@<unraid-ip> docker exec -it gemini-unraid-manager bash
  ```
- **From any Unraid terminal with one word (`gemini-unraid`):** run this once as root on Unraid to persist the shortcut in `/boot/config/go`:
  ```bash
  cat >> /boot/config/go <<'EOF'
  # gemini-unraid: attach to the Gemini Unraid Manager session
  printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
  chmod +x /usr/local/bin/gemini-unraid
  EOF
  printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
  chmod +x /usr/local/bin/gemini-unraid
  ```

## 6. First questions & built-in helpers

The agent has already read `/workspace/GEMINI.md` with your pools, shares, containers, VMs, and plugins. Good first prompts:

- *"What do you know about this server?"*
- *"Which containers are not running, and why?"*
- *"How full are my pools, and what is taking up the space?"*
- *"Check my ZFS pool status and recent errors in syslog."*

**How approvals work:**
- Read-only commands (`docker ps`, `logs <container>`, `host zpool status`, …) run automatically via `~/.gemini/antigravity-cli/settings.json` (`agy`) or `~/.gemini/policies/unraid-manager-allow.toml` (`gemini`).
- Modifying commands, network tools (`curl`, `wget`, `ssh`, …), inline code/package runners (`node -e`, `npx`, `python -c`), flash writes (when `/host/boot` is rw), and chained/multiline commands prompt you for approval first — with a `gemini-guard:` explanation for risky operations.
- Catastrophic commands (formatting disks, `rm -rf` on mount roots) and attempts to edit security guardrail configs are blocked outright by `gemini-guard`.

**Useful commands from a detached shell (`Ctrl-b` `d`):**

| Command | Purpose |
|---|---|
| `tmux attach -t main` | Return to the running agent session |
| `gemini-login --status` | Check whether credentials are valid |
| `gemini-login --url` | Print a pending OAuth URL cleanly on one line |
| `gemini-login` | Clear credentials and restart the session to re-login |
| `logs <container> [-n 200]` | Inspect container logs with escape/control sequences stripped |
| `host <command>` | Run a command on the Unraid host (e.g. `host zpool status`) |
| `boot-mode` | Print `/host/boot` mount mode (`ro`, `rw`, or `none`) |
| `/usr/local/bin/generate-gemini-md.sh` | Re-scan the host and refresh `/workspace/GEMINI.md` live |

## 7. Give the agent more access (optional, later)

By default, `/host/boot` is read-only and no shares are mounted.

- **Compose Manager Plus:** **Edit Stack** → **Compose File** → change `/boot:/host/boot:ro` to `:rw` or uncomment `/appdata` / `/media` under `volumes:` → **Save Changes** → **Compose Up**.
- **XML template:** Docker tab → container → **Edit** → change **Unraid Boot Config** to `Read/Write`, set **Container App Data**, or click *Add another Path* for a share (read-only recommended unless changes are needed) → **Apply**.

Restarting the container regenerates `/workspace/GEMINI.md` with the new paths while preserving everything you added under `## Custom`.

## 8. Switching CLIs, updating, and removing

- **Switch between `agy` and `gemini`:** Change `AGENT_CLI` to `agy` or `gemini` in `compose.yaml` (then **Compose Up**) or the XML template (then **Apply**). Configs and guardrails for both CLIs are seeded automatically under `/root/.gemini/`.
- **Update to a newer image:**
  - **Compose Manager Plus:** click **Update Stack** (or **Compose Pull** → **Compose Up**). Clicking *Compose Up* without pulling keeps the old local `:beta` image.
  - **XML template:** click **Force Update** (or **Apply Update**).
  - Your login, history, and custom `GEMINI.md` notes live in appdata and are preserved. Security policies (`unraid-manager-security.toml`) refresh automatically on start; `settings.json` and `hooks.json` merge new shipped defaults underneath your keys (leaving a `.bak` backup).
- **Remove:** Stop and remove the stack/container, then delete the two appdata folders (`home` and `workspace`).

## 9. Troubleshooting

- **Container doesn't appear at `https://antigravity.google.com`:**
  1. Confirm you completed the one-time sign-in in [step 4](#4-first-time-sign-in) and that your browser at `antigravity.google.com` is signed into the **same Google account**.
  2. Check **Docker → Logs** for `Remote: https://antigravity.google.com`. If it says Remote Control is disabled or requires `agy`, make sure `AGENT_CLI=agy` and `REMOTE_CONTROL=true`, then restart the stack/container.
  3. If you upgraded from an older image, ensure you pulled the latest image (**Update Stack** / **Compose Pull** → **Compose Up**).
- **OAuth login URL wraps or has extra spaces when copied:** Don't copy the wrapped URL from inside `tmux`. Close/reopen the Console to see the clean single-line URL printed before `tmux` attaches, copy it from **Docker → Logs**, or detach (`Ctrl-b` `d`) and run `gemini-login --url`.
- **`Host scan failed` in `GEMINI.md`:** The helper image (`alpine:3.21`) could not be pulled or `/var/run/docker.sock` isn't mounted. Check internet access and the Docker socket mount, then restart the container.
- **`exited ... Restarting in 5 s` loop:** Attach to the Console and read the error above the restart message. After 2 fast exits the wrapper drops `--continue`/`--resume`; after 3 fast exits it drops `--remote-control`; after 5 fast exits it stops restarting so the error stays on screen.
- **Health shows `unhealthy`:** Neither `agy` nor `gemini` is running in the container (for example, the restart loop gave up). Attach to inspect the terminal output, or restart the container.
- **Custom container icon:** The default icon loads from `https://raw.githubusercontent.com/bentrop/gemini-unraid-manager/main/assets/icon.png`. If your Unraid server has restricted outbound internet access, point `net.unraid.docker.icon` (Compose) or `<Icon>` (XML template) at a local image URL.
