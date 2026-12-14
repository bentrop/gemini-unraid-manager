# Getting Started

A step-by-step walk from an empty Docker tab to a working Antigravity CLI (`agy`) or Gemini CLI (`gemini`) session on your Unraid server — with the guardian safety boundary, first-time sign-in, and Remote Control from your browser or phone. Read the [README](../README.md) first for what this is and what it is not; see [security.md](security.md) for how the guardian and guardrails work.

## 1. What you need

- Unraid 7.x with Docker enabled.
- One of:
  - A **Google account** (recommended with default `AGENT_CLI=agy`, works with personal Google AI Pro / Ultra subscriptions),
  - A **Google AI Studio API key** (`GEMINI_API_KEY`), or
  - **Google Cloud Vertex AI** credentials.
- A browser on any device for the one-time OAuth sign-in (if not using an API key), and access to the Unraid web UI.
- The willingness to read what the agent proposes before you approve it. If you would not do the same work yourself on the command line, stop here.

## 2. Install on Unraid

By default, new installs use **two containers from the same image**:
1. **`gemini-unraid-manager-guardian`** holds the Docker socket and exposes a filtered Docker API + read-only host scan (`host-status`).
2. **`gemini-unraid-manager`** runs `agy` or `gemini` without ever touching the raw Docker socket.

*(Need `host …` commands or full Docker management? See [Switching Guardian ↔ Full Access](../README.md#switching-guardian--full-access-raw-docker-socket).)*

### Option A: Unraid Compose Manager Plus (recommended)

1. Open the Unraid web UI → **Docker** tab → scroll to **Compose** → click **Add New Stack**.
2. Name the stack `gemini-unraid-manager` and click **OK**.
3. Click the gear icon → **Edit Stack** → **Compose File** and paste [`compose.yaml`](../compose.yaml).
4. Review the settings before saving:
   - **`AGENT_CLI`**: `agy` (default — **if you are not sure what to choose, stick with `agy`**; supports **Google AI Pro/Ultra** sign-in and automatic **Remote Control**) or `gemini` (`@google/gemini-cli` — for `GEMINI_API_KEY`, Vertex AI, or Enterprise Code Assist).
   - **`REMOTE_CONTROL` / `REMOTE_CONTROL_NAME`**: `"true"` (default) runs Antigravity's named Remote Control daemon automatically when `AGENT_CLI=agy`, keeping one stable instance name (default: container hostname, e.g. `gemini-unraid-manager`). Set `REMOTE_CONTROL="false"` or `REMOTE_CONTROL_NAME="off"` for Console/SSH only.
   - **Volume paths**: change `/mnt/user/appdata/gemini-unraid-manager/...` if your appdata lives on a specific pool (e.g. `/mnt/cache/appdata/...`). Touching a non-existent path under `/mnt/user` causes Unraid to create a new share.
   - **`TZ` / `GEMINI_LANG`**: set your timezone (e.g. `Europe/Berlin`) and optional language for answers and permission explanations (`de`, `fr`, `es`, …).
   - **Auth**: leave API key / Vertex AI variables commented out to sign in with Google OAuth, or uncomment them to skip OAuth.
5. Click **Save Changes**, then click **Compose Up**.

### Option B: Unraid Docker XML templates

1. **Install the guardian first:** Load [`templates/gemini-unraid-manager-guardian.xml`](../templates/gemini-unraid-manager-guardian.xml) (**Docker** → **Add Container**). Leave all fields at defaults, click **Apply**, enable **Autostart**, and drag `gemini-unraid-manager-guardian` **above** `gemini-unraid-manager` in the Docker tab so it starts first at boot.
2. **Install the manager:** Load [`templates/gemini-unraid-manager.xml`](../templates/gemini-unraid-manager.xml). Settings worth checking:

| Field | What to do |
|---|---|
| **Guardian** | Leave `/var/run/gemini-guardian` → `/run/guardian` (read-only). Only swap for `/var/run/docker.sock` if you explicitly want root-equivalent full access. |
| **Agent CLI** | `agy` (default — stick with `agy` if unsure; Google AI Pro/Ultra + Remote Control) or `gemini` (API key / Vertex AI / Enterprise). |
| **Remote Control** / **Name** | Leave `true` for `https://antigravity.google.com` with one stable name (default: container hostname), or set `false` / `off` to disable. |
| **Data** and **Workspace** | Default is `/mnt/user/appdata/gemini-unraid-manager/...`. Adjust both if your appdata lives elsewhere (e.g. `/mnt/cache/appdata`). |
| **Timezone** / **Language** | Your timezone (e.g. `Europe/Berlin`) and optional language for answers & permission explanations. |
| **Gemini API Key** | Leave empty for Google OAuth sign-in, or enter an AI Studio key. |
| **Unraid Boot Config** | Leave read-only. |

Do **not** enable Privileged on `gemini-unraid-manager`. Only the guardian runs privileged (with `--network none`) for its read-only host scan.

## 3. Check the startup log

Wait until both containers show as started in the Docker tab, then click `gemini-unraid-manager` → **Logs**. You should see:

```text
------------------------------------------------------------------------
Gemini Unraid Manager is running (CLI: agy).
  Remote  : https://antigravity.google.com  (instance: 'gemini-unraid-manager')
  Console : Unraid Docker tab -> Console  (or: docker exec -it gemini-unraid-manager bash)
  Access  : Guardian proxy (/run/guardian/docker.sock)  |  Boot flash: ro
  Mode    : default  |  Sandbox: blocked (userns blocked)
  Audit   : on (Docker logs + guardian/Unraid syslog)
  Login: Antigravity CLI (agy) — open Console to complete Google sign-in once (or set GEMINI_API_KEY).
  Next    : 1) Docker tab -> Console -> open the sign-in URL -> paste the code
            2) Open WebUI (https://antigravity.google.com) or stay in Console
  Tools   : detach with Ctrl-b d, then run 'doctor' or 'gemini-config'
------------------------------------------------------------------------
```

## 4. First-time sign-in

If you set `GEMINI_API_KEY` or Vertex AI variables, jump straight to [step 5](#5-connect-and-use-it-day-to-day).

Otherwise, sign in once via the Console (required before Remote Control can connect):

1. Open **Docker** tab → click `gemini-unraid-manager` → **Console**.
2. Before `tmux` attaches, the plain terminal shows a **guided 3-step sign-in card** with a clean, single-line clickable URL (plus a QR code on larger terminals; the URL is also printed in **Docker → Logs** and `gemini-login --url`).
3. Open that URL in any browser, sign in with your Google account, and copy the authorization code.
4. Paste the code **directly at the Console prompt** and press **Enter** — it forwards the code cleanly to `agy`, wakes the Remote Control daemon immediately, and attaches you to the session.

Credentials are saved in the persisted **Data** folder (`/root/.gemini/`) and survive container restarts and image updates.

## 5. Connect and use it day-to-day

- **Browser or phone (Remote Control, default with `AGENT_CLI=agy`):** Click **WebUI** on `gemini-unraid-manager` in Unraid's Docker tab (or open **[https://antigravity.google.com](https://antigravity.google.com)**) signed into the same Google account and pick `gemini-unraid-manager` (or your `REMOTE_CONTROL_NAME`) from the instance switcher — the daemon comes online within seconds of finishing step 4 and keeps the same name across restarts. On iOS/Android, add `antigravity.google.com` to your home screen as a **PWA** for approval push notifications (`gemini-config remote-qr` prints a phone QR code).
- **Unraid Web Console:** **Docker** tab → `gemini-unraid-manager` → **Console**. Press `Ctrl-b` then `d` to detach while keeping the agent running; hold **Shift** while dragging to copy text. From the detached shell, run `doctor` for a full health & guard check or `gemini-config` for a settings menu.
- **SSH / host shortcut:** `ssh -t root@<unraid-ip> docker exec -it gemini-unraid-manager bash` (or set up the one-word `gemini-unraid` shortcut — see [usage.md](usage.md#unraid-host-command-gemini-unraid)).

## 6. First questions & approvals

Good first prompts (the agent already has `/workspace/GEMINI.md`):

- *"What do you know about this server?"*
- *"Which containers are not running, and why?"*
- *"Run `host-status` and check my pool and SMART health."* *(Note: `host-status` wakes spun-down disks.)*

Read-only commands (`docker ps`, `logs <container> --grep error -i`, `host-status`, …) run smoothly under `request-review` (Guardian installs stay on `default` unsandboxed mode to protect `/proc/sys`; raw-socket installs that opt into `--security-opt seccomp=unconfined --security-opt systempaths=unconfined` automatically switch to `Auto` mode with fast read-only bypass). Any modifying or risky action pauses for your approval — the agent explains in 1–2 plain-English sentences what will change before the prompt appears, and `gemini-guard` adds an explicit warning on risky actions (and blocks catastrophic operations, `.bashrc` edits, & guardrail/audit edits outright). See [security.md](security.md#testing-gemini-guard-safely) for a 30-second self-test.

### Understanding Approval Prompts

When a command or file edit pauses for approval, read the actual command shown — not just the summary:

- **Allow once (`y`):** Safest default for every change. Approves only this single action.
- **Always allow:** Saves a permanent prefix rule into `~/.gemini/antigravity-cli/settings.json`. **Never click "Always allow" on `host`, `docker`, `sh`, `bash`, `rm`, or `sudo`** — a broad prefix like `command(host)` would silently approve *every* future `host ...` command (unless caught by `gemini-guard`).
- **Deny (`n`):** Refuses the action without running it.
- **Undo a wrong "Always allow":** Detach (`Ctrl-b` `d`) and run `gemini-config allow-list` (flags overly broad rules with `[DANGER]`), then `gemini-config remove-allow <number>` or `gemini-config reset-allow` — this also live-reloads the Remote Control daemon so browser sessions pick up the fix immediately. (`doctor` warns automatically if an overly broad rule is present.)

## 7. Give the agent more access (optional, later)

By default, the guardian limits Docker calls, `/host/boot` is read-only, and no user shares are mounted.

- **Add a share or `/appdata`:** Uncomment the read-only mount in `compose.yaml` (and **Compose Up**) or use *Add another Path* in the XML template (read-only recommended).
- **Allow `/boot` edits:** Change `/boot:/host/boot:ro` to `:rw`.
- **Full Docker + `host` access:** See [Full access instead](../README.md#full-access-instead-no-guardian).

Restarting regenerates `/workspace/GEMINI.md` with the new paths while keeping everything under `## Custom`.

## 8. Updating, switching CLIs, and removing

- **Update:**
  - **Compose Manager Plus:** click **Update Stack** (or **Compose Pull** → **Compose Up**). Clicking *Compose Up* alone reuses the old local `:latest` image.
  - **XML templates:** click **Force Update** (or **Apply Update**) on both containers.
  - Login, history, and `## Custom` persist in appdata. Security policies refresh automatically; settings merge new defaults underneath your keys (preserving your `toolPermission` and allowlist).
- **Switch between `agy` and `gemini`:** Change `AGENT_CLI` to `agy` or `gemini` and restart the stack/container.
- **Remove:** Stop and remove both containers/the stack, then delete the two appdata folders (`home` and `workspace`).

## 9. Troubleshooting

- **Container doesn't appear at `https://antigravity.google.com`:** Confirm you finished step 4 with the same Google account, check **Docker → Logs** for `Remote  : https://antigravity.google.com`, and run `docker exec gemini-unraid-manager doctor` to see whether sign-in is pending or expired.
- **Browser Remote Control hangs on *"Working"* (stale relay or lost approval prompt):** If outbound TURN traffic (`3478`/`443`) dropped after a `turnc` error or a prompt never re-appeared after reloading the browser, run `docker exec gemini-unraid-manager doctor` and `docker exec gemini-unraid-manager gemini-config pending` from Console. The relay watchdog automatically restarts `agy remote-control serve` on repeated `turnc` errors without losing conversations, or you can run `docker exec gemini-unraid-manager gemini-config pending --cancel` to cancel stuck browser prompt state and reconnect immediately without restarting the container.
- **`No Docker access` / `no guardian scan socket`:** Check that `gemini-unraid-manager-guardian` is running and mounted at `/var/run/gemini-guardian` → `/run/guardian:ro`. If the guardian starts after the manager at boot, `GEMINI.md` refreshes automatically once it is reachable.
- **OAuth URL wraps with spaces when copied:** Don't copy from inside `tmux`. Reopen **Console** to see the clean single-line URL before `tmux` attaches, copy from **Docker → Logs**, or detach (`Ctrl-b` `d`) and run `gemini-login --url`.
- **`exited ... Restarting in 5 s` loop:** Attach to Console to read the error. After 2 fast exits the wrapper drops `--continue`/`--resume`; after 3 fast exits it drops `--remote-control`; after 5 fast exits it stops restarting.
- **Health shows `unhealthy`:** Run `docker exec gemini-unraid-manager doctor` for the exact cause (on the manager: `tmux` CLI or Remote Control daemon stopped; on the guardian: `docker.sock`, `scan.sock`, or `audit.sock` missing).
