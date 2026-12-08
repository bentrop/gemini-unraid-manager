# Getting Started

A step-by-step walk from an empty Docker tab to a working Gemini CLI session on
your Unraid server. Read the [README](../README.md) first for what this is and
what it is not; this page only covers the how.

## 1. What you need

- Unraid 7.x with Docker enabled.
- A **Google account** (for interactive OAuth login), a **Google AI Studio API key** (`GEMINI_API_KEY`), or **Vertex AI** credentials.
- A browser on any device for the OAuth login (if not using an API key), and a terminal (the Unraid web UI's console is enough).
- The willingness to read what Gemini proposes before you approve it. If you would not do the same work yourself on the command line, stop here.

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

The `net.unraid.docker.*` labels in `compose.yaml` automatically wire up the container icon and `bash` Console button in Unraid's Docker tab.

### Option B: Unraid Docker XML template

Either build the image locally (see [README](../README.md#building-and-testing-locally)) or pull `ghcr.io/bentrop/gemini-unraid-manager:beta`, and load `unraid-template.xml` into Unraid's Docker tab (**Add Container**).

## 3. Fill in the template

Settings worth a look; leave everything else at its default:

| Field | What to do |
|---|---|
| **Agent CLI** | Choose `gemini` (`@google/gemini-cli`, default) or `agy` (Antigravity CLI). Both are installed in the image and share `GEMINI.md` and `gemini-guard`. |
| **Data** and **Workspace** | Default is `/mnt/user/appdata/gemini-unraid-manager/...`. If your appdata share lives somewhere else (for example `/mnt/cache/appdata`), change both paths now. |
| **Timezone** | Your timezone, e.g. `Europe/Berlin`. |
| **Language** | Leave empty for English, or `de`, `fr`, ... for answers in that language. |
| **Gemini API Key** | Leave empty if you will log in with your Google account (OAuth). Fill it to use a Google AI Studio API key instead. |
| **Unraid Boot Config** | Leave read-only for now. |

Do **not** enable Privileged. It is not needed; host commands run through a helper container.

Click **Apply**. Wait until the Docker tab shows it as started, then click the container icon → **Logs**. You should see:

```
GEMINI.md generated at /workspace/GEMINI.md
Gemini Unraid Manager is running.
  Attach: docker exec -it gemini-unraid-manager tmux attach -t main
  Login: not logged in yet — attach and complete the Google sign-in once (or set GEMINI_API_KEY)
```

## 4. Open the session

Gemini CLI runs inside a `tmux` session in the container. Any interactive shell in the container attaches to it automatically, so:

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

**Leaving the session without stopping Gemini:** press `Ctrl-b`, release, then `d`. That detaches; Gemini keeps running. Simply closing the console window has the same effect.

## 5. Log in

If you did not set `GEMINI_API_KEY`, Gemini CLI will walk you through signing in on first start:

1. Choose **Login with Google** (or your preferred auth method).
2. Because `NO_BROWSER=true` is set in the container, Gemini CLI prints a login URL instead of launching a browser.
3. Open the URL in any browser (hold **Shift** while dragging in the Unraid web console to select text), sign in, and paste the authorization code back into the terminal.

Credentials are stored in the persisted **Data** folder (`/root/.gemini/oauth_creds.json`) and survive container restarts and updates.

To check auth status or re-authenticate later: detach with `Ctrl-b` `d`, then run `gemini-login --status` or `gemini-login`.

## 6. First questions

Gemini has already read `/workspace/GEMINI.md` with your pools, shares, containers, VMs and plugins. Good first prompts:

- *What do you know about this server?*
- *Which containers are not running, and why?*
- *How full are my pools, and what is taking the space?*

Read-only commands (`docker ps`, `logs <container>`, `host zpool status`, ...) are allowed by `~/.gemini/policies/unraid-manager-allow.toml` (for `gemini`) and `~/.gemini/antigravity-cli/settings.json` (for `agy`). Modifying commands, `web_fetch`, and chained commands prompt you for approval first. Catastrophic commands (formatting disks, `rm -rf` on mount roots) and attempts to edit security guardrail configs are blocked outright by `gemini-guard`, and risky commands (downloads piped to shell, inline `node`/`npx`, network tools, flash writes) prompt with a `gemini-guard:` explanation.

## 7. Give Gemini more access (optional, later)

Edit the container in Unraid's Docker tab:

- **Unraid Boot Config** → change `Read Only` to `Read/Write` to allow plugin installs or template edits.
- **Container App Data** (advanced view) → set to `/mnt/user/appdata` read-only to inspect other containers' configs.
- **Any share** → *Add another Path* (read-only recommended unless Gemini should modify files).

**Apply** restarts the container and regenerates `GEMINI.md` while keeping everything under `## Custom`.
