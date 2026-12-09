<p align="center">
  <img src="assets/icon.png" alt="Gemini Unraid Manager" width="128" height="128">
</p>

<h1 align="center">Gemini Unraid Manager</h1>

[Antigravity CLI (`agy`)](https://antigravity.google) or [Gemini CLI (`gemini`)](https://github.com/google-gemini/gemini-cli) set up as an **Unraid administrator**: an always-on container that looks after your containers, storage, VMs, plugins, and configuration from **your browser or phone** ([antigravity.google.com](https://antigravity.google.com)), the **Unraid web console**, or **SSH**. Switch between `agy` (default) and `gemini` at any time via `AGENT_CLI=agy|gemini`. It asks before it acts, as long as you keep permission prompts on and read them.

Ported from [mygrexit/claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager).

> ⚠️ **For experienced Unraid users only.** An AI agent on your server can do serious damage. If you would not do the same work yourself on the Unraid command line, this is not for you. Read [Security](docs/security.md) and the [Disclaimer](#disclaimer), and keep backups.

On every start it scans your server (pools, array, SMART, containers, VMs, plugins, User Scripts, shares, network) and writes `/workspace/GEMINI.md`, so the agent starts with a picture of *your* server and the rules for working on it.

## Two Ways to Run It

| | **With the guardian** *(default)* | **Full access** *(opt-in)* |
|---|---|---|
| **Apps** | `gemini-unraid-manager` + `gemini-unraid-manager-guardian` | `gemini-unraid-manager` only |
| **Docker** | List, logs, stats, start, stop, restart; everything else refused, including `docker inspect` (shows passwords) | Everything |
| **Host** | Read-only overview via `host-status` (system, SMART, ZFS, btrfs, array, VMs, plugins, network) | Any command through `host …` (as root) |
| **Boundary** | The guardian, a separate container; the agent never holds the raw Docker socket | None: the Docker socket is root on the host |

The guardian is the same image running in a second container (`--network none`, rules built into the image, Docker filter running without capabilities). Details: **[docs/security.md](docs/security.md#guardian)**.

## What This Is For

An **interactive admin assistant** with you in the loop — *"Plex won't start, find out why"*, *"what is filling up the cache pool?"*, *"check ZFS pool health and SMART status"*, *"help me set up a container for X"* — from your browser/phone via Remote Control, the Unraid console, or SSH. It is **not** a monitoring tool, **not** an autonomous operator, and **not** a coding environment.

## Quick Start

Full step-by-step walkthrough: **[docs/getting-started.md](docs/getting-started.md)**.

### Option A: Unraid Compose Manager Plus (recommended)

1. **Docker** tab → **Compose** → **Add New Stack** → name it `gemini-unraid-manager`.
2. **Edit Stack** → **Compose File** → paste [compose.yaml](compose.yaml) (includes both the guardian and manager services, safe read-only defaults, and resource limits).
3. Review `AGENT_CLI` (`agy` default, or `gemini`), `TZ`, and the appdata paths (`/mnt/user/appdata/...`).
4. Click **Save Changes**, then **Compose Up**.
5. Open `gemini-unraid-manager` → **Console** to complete the one-time Google sign-in (below).

### Option B: Unraid Docker XML templates

1. Install **`gemini-unraid-manager-guardian`** from [unraid-template-guardian.xml](unraid-template-guardian.xml) first, enable autostart, and drag it **above** `gemini-unraid-manager` in the Docker tab (boot start order).
2. Install **`gemini-unraid-manager`** from [unraid-template.xml](unraid-template.xml). Adjust the two appdata paths if yours is not `/mnt/user/appdata`.
3. Open **Console** to complete the one-time sign-in.

## Usage

### 1. First-time sign-in (once)

Skip this if you set `GEMINI_API_KEY` or Vertex AI variables.

1. In Unraid's **Docker** tab, click `gemini-unraid-manager` → **Console**.
2. Before `tmux` attaches, the plain terminal shows a **guided 3-step sign-in card** with a clean, single-line clickable Google Sign-In URL (plus a scannable QR code on larger terminals, also written to **Docker → Logs** and `gemini-login --url`).
3. Open that URL in any browser, sign in with your Google account, and copy the authorization code.
4. Paste the authorization code **right at the Console prompt** and press **Enter** — it forwards the code to `agy`, wakes the Remote Control daemon immediately, and attaches you to the session.

Credentials persist in appdata (`/root/.gemini/`) across restarts and image updates.

### 2. Connect day-to-day

- **Browser or phone (Remote Control, default with `AGENT_CLI=agy`):** Click **WebUI** on `gemini-unraid-manager` in Unraid's Docker tab (or open **[https://antigravity.google.com](https://antigravity.google.com)**) signed into the same Google account and pick `gemini-unraid-manager` (or your `REMOTE_CONTROL_NAME`) in the instance switcher. Runs as a supervised persistent daemon (`REMOTE_CONTROL_MODE=daemon`, default) so the instance keeps one stable name across restarts. On mobile, add `antigravity.google.com` to your home screen as a **PWA** for push notifications when an action awaits approval (`gemini-config remote-qr` prints a scannable phone QR code). (Set `REMOTE_CONTROL=false` or `REMOTE_CONTROL_NAME=off` to disable.)
- **Unraid Web Console:** **Docker** tab → `gemini-unraid-manager` → **Console** (`Ctrl-b` then `d` detaches without stopping the agent; hold **Shift** while dragging to copy text; a subtle bottom status bar reminds you of the shortcuts).
- **Self-check & settings helpers:** Detach (`Ctrl-b` `d`) and run `doctor` for a full health & guard self-check, or `gemini-config` for an interactive configuration menu.
- **SSH / host shortcut:** `ssh -t root@<unraid-ip> docker exec -it gemini-unraid-manager bash` (or install the one-word `gemini-unraid` shortcut — see [docs/usage.md](docs/usage.md)).

### 3. Switching between Guardian and Full Access

#### Switching an existing install to the guardian

Existing installs with `/var/run/docker.sock` keep working in **full access** mode after updating. To switch to the guardian:

- **Compose Manager Plus:** Update your stack to match [compose.yaml](compose.yaml) (adds `gemini-unraid-manager-guardian` and swaps `/var/run/docker.sock` for `/var/run/gemini-guardian:/run/guardian:ro`), then **Update Stack**.
- **XML templates:** Install `gemini-unraid-manager-guardian` (autostart on, above `gemini-unraid-manager`), then edit `gemini-unraid-manager`: remove `/var/run/docker.sock` and add host `/var/run/gemini-guardian` → container `/run/guardian` (read-only).

The startup log then prints `Docker: through the guardian's filter`. Login, settings, history, and your `## Custom` section stay intact.

#### Full access instead (no guardian)

To give the agent the raw Docker socket (`host …` commands and full container management, root-equivalent on the host):

- **Compose Manager Plus:** Remove the `gemini-unraid-manager-guardian` service and swap `/var/run/gemini-guardian:/run/guardian:ro` for `/var/run/docker.sock:/var/run/docker.sock:rw`.
- **XML template:** Remove the `/run/guardian` path and add host `/var/run/docker.sock` → container `/var/run/docker.sock` (read/write).

The startup log then prints `Docker: raw socket mounted`.

### 4. Updating

- **Compose Manager Plus:** Click **Update Stack** (or **Compose Pull** → **Compose Up**). Clicking *Compose Up* alone reuses the old local `:beta` image.
- **XML templates:** Click **Force Update** (or **Apply Update**) on both `gemini-unraid-manager-guardian` and `gemini-unraid-manager` (they share the same image).

## Documentation

- **[docs/getting-started.md](docs/getting-started.md)** — step-by-step installation, first-time login, Remote Control, updating, and troubleshooting
- **[docs/usage.md](docs/usage.md)** — connecting, `gemini-unraid` host command, detached-shell helpers (`host-status`, `logs`, `gemini-login`), `AGENT_CLI=agy|gemini` comparison, environment variables, local builds
- **[docs/security.md](docs/security.md)** — guardian architecture, access control, `agy` `toolPermission` modes, `gemini-guard` tiers & interactive self-test, prompt injection
- **[docs/ca-readiness.md](docs/ca-readiness.md)** — Community Applications submission checklist
- **[docs/hardening-ideas.md](docs/hardening-ideas.md)** — future hardening backlog

## Disclaimer

**This tool gives an AI model access to your Unraid server.** You are responsible for what the agent does on your system. Review every action before confirming, start with the guardian and read-only access, and keep backups. This project is not affiliated with or endorsed by Lime Technology (Unraid) or Google.

Provided as-is under the [MIT license](LICENSE), without warranty of any kind.

## Credits

Ported from [claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager) by mygrexit (socket proxy idea and first version by drxen00).

## License

[MIT](LICENSE)
