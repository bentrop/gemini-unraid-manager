# Getting Started

A step-by-step walk from an empty Docker tab to a working Gemini CLI (`gemini`)
or Antigravity CLI (`agy`) session on your Unraid server. Read the
[README](../README.md) first for what this is and what it is not; this page
only covers the how.

## 1. What you need

- Unraid 7.x with Docker enabled.
- A **Google account** (for interactive OAuth login), a **Google AI Studio API key** (`GEMINI_API_KEY`), or **Vertex AI** credentials.
- A browser on any device for the OAuth login (if not using an API key), and a terminal (the Unraid web UI's console is enough).
- The willingness to read what the agent proposes before you approve it. If you would not do the same work yourself on the command line, stop here.

## 2. Install on Unraid

### Option A: Unraid Compose Manager Plus

If you use the **Docker Compose Manager** / **Compose Manager Plus** plugin on Unraid:

1. Open the Unraid web UI → **Docker** tab → scroll to the **Compose** section → click **Add New Stack**.
2. Name the stack `gemini-unraid-manager` and click **OK**.
3. Click the gear icon next to the stack → **Edit Stack** → **Compose File**.
4. Paste the contents of [`compose.yaml`](../compose.yaml) into the editor.
5. Check the settings before saving:
   - **`AGENT_CLI`**: `gemini` (`@google/gemini-cli`, default) or `agy` (Antigravity CLI).
   - **Volume paths**: change `/mnt/user/appdata/gemini-unraid-manager/...` if your appdata share lives on a specific pool (e.g. `/mnt/cache/appdata/...`). Touching a non-existent path under `/mnt/user` causes Unraid to create a new share.
   - **`TZ` / `GEMINI_LANG`**: set your timezone (e.g. `Europe/Berlin`) and optional response language.
   - **Auth**: leave API key / Vertex AI variables commented out to sign in with your Google account via OAuth, or uncomment `GEMINI_API_KEY` / Vertex AI variables as needed.
   - **Building locally instead of GHCR**: clone the repo into appdata (e.g. `/mnt/user/appdata/gemini-unraid-manager-src`), comment out `image:` (or keep a local tag), and uncomment the `build:` block in `compose.yaml`.
6. Click **Save Changes**, then click **Compose Up**.

The `net.unraid.docker.*` labels in `compose.yaml` automatically wire up the container icon (once the repo is public) and `bash` Console button in Unraid's Docker tab.

### Option B: Unraid Docker XML template

Either build the image locally (see [README](../README.md#building-and-testing-locally)) or pull `ghcr.io/bentrop/gemini-unraid-manager:beta`, and load [`unraid-template.xml`](../unraid-template.xml) into Unraid's Docker tab (**Add Container**).

Settings worth a look; leave everything else at its default:

| Field | What to do |
|---|---|
| **Agent CLI** | Choose `gemini` (`@google/gemini-cli`, default) or `agy` (Antigravity CLI). Both are installed in the image and share `GEMINI.md` and `gemini-guard`. |
| **Data** and **Workspace** | Default is `/mnt/user/appdata/gemini-unraid-manager/...`. If your appdata share lives somewhere else (for example `/mnt/cache/appdata`), change both paths now. |
| **Timezone** | Your timezone, e.g. `Europe/Berlin`. |
| **Language** | Leave empty for English, or `de`, `fr`, ... for answers in that language. |
| **Gemini API Key** | Leave empty if you will log in with your Google account (OAuth). Fill it to use a Google AI Studio API key instead (or configure Vertex AI under Advanced). |
| **Unraid Boot Config** | Leave read-only for now. |

Do **not** enable Privileged. It is not needed; host commands run through a helper container.

## 3. Check the startup log

Wait until the Docker tab shows `gemini-unraid-manager` as started, then click the container icon → **Logs**. You should see:

```text
GEMINI.md generated at /workspace/GEMINI.md
Gemini Unraid Manager is running (CLI: gemini).
  Attach: docker exec -it gemini-unraid-manager tmux attach -t main
  Login: not logged in yet — attach and complete the Google sign-in once (or set GEMINI_API_KEY)
```

## 4. Open the session

The active CLI (`gemini` or `agy`) runs inside a `tmux` session in the container. Any interactive shell in the container attaches to it automatically, so:

- **From the web UI:** Docker tab → click the container icon → **Console**.
- **From your computer over SSH:**
  ```bash
  ssh -t root@<unraid-ip> docker exec -it gemini-unraid-manager bash
  ```
- **From any Unraid terminal with one word**, `gemini-unraid`, after adding it to `/boot/config/go`:
  ```bash
  cat >> /boot/config/go <<'EOF'
  # gemini-unraid: attach to the Gemini Unraid Manager session
  printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
  chmod +x /usr/local/bin/gemini-unraid
  EOF
  printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
  chmod +x /usr/local/bin/gemini-unraid
  ```

**Leaving the session without stopping the agent:** press `Ctrl-b`, release, then `d`. That detaches; the agent keeps running, and you land in a plain shell (`tmux attach -t main` goes back in, `exit` closes the window). Simply closing the console window has the same effect.

**Copying text & scrolling in the Unraid Console:** `tmux` has mouse support enabled, so a plain drag selects inside tmux rather than in your browser. Hold **Shift** while dragging to select and copy text with the browser. Use the mouse wheel or `Ctrl-b` `[` (`q` to exit scrollback) to scroll history.

## 5. Log in

If you did not set `GEMINI_API_KEY` or Vertex AI variables, the CLI walks you through signing in on first start:

1. Choose **Login with Google** (or follow the Google Sign-In prompt in `agy`).
2. Because `NO_BROWSER=true` is set in the container, the CLI prints a login URL instead of launching a browser.
3. Open the URL in any browser (hold **Shift** while dragging in the Unraid web console to select text), sign in, and paste the authorization code back into the terminal.

Credentials are stored in the persisted **Data** folder (`/root/.gemini/`) and survive container restarts and image updates.

To check auth status or re-authenticate later:
- Detach with `Ctrl-b` `d` and run `gemini-login --status`.
- For **`gemini`**: run `gemini-login` from the detached shell to clear cached OAuth credentials and restart the session.
- For **`agy`**: run `/logout` or `/login` inside `agy` (or detach and run `gemini-login` to restart the session).

## 6. First questions

The agent has already read `/workspace/GEMINI.md` with your pools, shares, containers, VMs and plugins. Good first prompts:

- *What do you know about this server?*
- *Which containers are not running, and why?*
- *How full are my pools, and what is taking the space?*

Read-only commands (`docker ps`, `logs <container>`, `host zpool status`, ...) are allowed by `~/.gemini/policies/unraid-manager-allow.toml` (for `gemini`) and `~/.gemini/antigravity-cli/settings.json` (for `agy`). Modifying commands, `web_fetch`, and chained/multiline commands prompt you for approval first. Catastrophic commands (formatting disks, `rm -rf` on mount roots) and attempts to edit security guardrail configs are blocked outright by `gemini-guard`, and risky commands (downloads piped to shell, inline `node`/`npx`/`python`, network tools, flash writes) prompt with a `gemini-guard:` explanation.

## 7. Give the agent more access (optional, later)

By default, `/host/boot` is read-only and no shares are mounted.

- **Compose Manager Plus:** **Edit Stack** → **Compose File** → change `/boot:/host/boot:ro` to `:rw` or uncomment `/appdata` / `/media` under `volumes:` → **Save Changes** → **Compose Up**.
- **XML template:** Docker tab → container → **Edit** → change **Unraid Boot Config** to `Read/Write`, set **Container App Data**, or click *Add another Path* for a share (read-only recommended unless changes are needed) → **Apply**.

Restarting the container regenerates `/workspace/GEMINI.md` with the new paths while preserving everything under `## Custom`.

## 8. Switching CLIs, updating, and removing

- **Switch between `gemini` and `agy`:** Change `AGENT_CLI` to `gemini` or `agy` in `compose.yaml` (and **Compose Up**) or the XML template (and **Apply**). Configs for both CLIs are seeded automatically under `/root/.gemini/`.
- **Update:** Pull/rebuild the image (**Compose Up** or **Force Update**). Your login, history, and custom settings live in the **Data** folder. Security policies (`unraid-manager-security.toml`) refresh automatically on start; `settings.json` and `hooks.json` merge new shipped defaults underneath your keys (leaving a `.bak` backup).
- **Remove:** Stop and remove the stack/container, then delete the two appdata folders (`home` and `workspace`).

## 9. Troubleshooting

- **`Host scan failed` in `GEMINI.md`:** The helper image (`alpine:3.21`) could not be pulled or the Docker socket isn't mounted. Check internet access and `/var/run/docker.sock`, then restart the container.
- **`exited ... Restarting in 5 s` loop:** Attach to the Console and read the error above the restart message. After 2 fast exits the wrapper drops `--resume`/`--continue`; after 5 fast exits it stops restarting so the output stays on screen.
- **Health shows `unhealthy`:** Neither `gemini` nor `agy` is running in the container (for example, the restart loop gave up). Attach to inspect the terminal output, or restart the container.
- **Icon doesn't appear while repo is private:** The default icon URL points to `raw.githubusercontent.com`; make the repo public or point `net.unraid.docker.icon` / `<Icon>` at a local or public URL.
