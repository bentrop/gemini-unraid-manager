<p align="center">
  <img src="assets/icon.png" alt="Gemini Unraid Manager" width="128" height="128">
</p>

<h1 align="center">Gemini Unraid Manager</h1>

Your AI **Unraid system administrator** — inspect pools, SMART health, Docker stacks, container logs, VMs, and shares, troubleshoot issues, and manage containers right from your **browser or phone** ([antigravity.google.com](https://antigravity.google.com)), the **Unraid web console**, or **SSH**.

Powered by Google's [Antigravity CLI (`agy`)](https://antigravity.google) (default and recommended for almost everyone — works with personal Google AI Pro / Ultra accounts, Gemini API keys, and Vertex AI). Scans your server on startup so it knows your exact layout, asks before making changes, enforces built-in safety guardrails (`gemini-guard`), and records a secret-redacted audit log.

> **CLI choice (`AGENT_CLI`):** **Stick with the default `agy`.** An optional `AGENT_CLI=gemini` mode ([`@google/gemini-cli`](https://github.com/google-gemini/gemini-cli)) is included in the image, but it is **fully experimental and untested**; use it only if you explicitly want to experiment with it.

Ported from [mygrexit/claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager) (socket proxy design and initial version by drxen00).

> ⚠️ **For experienced Unraid users only.** Read and understand every command before approving it, keep backups, and review [docs/security.md](docs/security.md).

---

## Safety Model in 5 Lines

1. **Guardian by default:** `gemini-unraid-manager-guardian` holds the Docker socket and only permits container list, logs, stats, top, start, stop, restart, and a fixed read-only `host-status` scan (`exec`, `create`, `rm`, and `inspect` are refused outside the container).
2. **Read-only & private defaults:** `/boot` is mounted read-only (`/host/boot:ro`), no user shares are mounted, sensitive config/credential files under `/root` are kept `0600`/`0700`, and `agy` runs in `request-review` (`default` behind Guardian to keep `/proc/sys` confined, or `auto` when the terminal sandbox probe passes).
3. **Hard guardrails (`gemini-guard`):** Blocks disk formatting, wipes, new partition tables, mount-root deletion, `.bashrc`/`.profile` edits, and guardrail/audit tampering; forces an explicit approval prompt on output redirections to files, recursive `rm` outside `/tmp`, `docker compose down`, destructive `git`, credential/SSH/`git config` edits, archive extractions into sensitive paths, plugins, SMART changes, network tools, and edits to its own rules.
4. **Tamper-evident audit log (`gemini-audit`):** Every tool call logs one secret-redacted line to Docker Logs — and, behind the guardian, to the guardian's log and the **Unraid syslog**, paired with a 60-second integrity watcher (`guardian-watch`).
5. **Opt-in full access:** Mounting `/var/run/docker.sock` directly unlocks `host ...` commands and full Docker access, which is **root-equivalent on the host** (guardrails reduce accidents, not a security boundary).

---

## Install on Unraid

Choose **Guardian mode (recommended default)** for a strict safety boundary, or **Without Guardian (full access)** if you explicitly want full Docker and `host ...` root access.

### With Guardian Mode (Recommended Default)

Two containers run from the same image: `gemini-unraid-manager-guardian` holds the Docker socket and exposes a restricted proxy + read-only `host-status` + syslog audit sink, while `gemini-unraid-manager` never touches the raw Docker socket.

- **Community Applications (Apps tab) / Unraid XML Templates:**
  1. Install **`gemini-unraid-manager-guardian`** first (from **Apps**, or via [templates/gemini-unraid-manager-guardian.xml](templates/gemini-unraid-manager-guardian.xml)). Leave all defaults, click **Apply**, enable **Autostart**, and drag it **above** `gemini-unraid-manager` in the Docker tab so it starts first.
  2. Install **`gemini-unraid-manager`** (from **Apps**, or via [templates/gemini-unraid-manager.xml](templates/gemini-unraid-manager.xml)). Adjust the two appdata paths if yours is not `/mnt/user/appdata`, leave `AGENT_CLI=agy`, and click **Apply**.
- **Unraid Compose Manager Plus:**
  1. **Docker** tab → **Compose** → **Add New Stack** → name it `gemini-unraid-manager`.
  2. Paste [compose.yaml](compose.yaml) (includes both guardian and manager with safe defaults), adjust `TZ` / appdata paths, click **Save Changes** → **Compose Up**.

### Without Guardian Mode (Full Access / Raw Docker Socket — Opt-In)

Gives the agent the raw Docker socket and `host ...` commands as **root on Unraid** (`gemini-guard` still reduces accidents, but it is not a security boundary).

- **Community Applications (Apps tab) / Unraid XML Template:**
  1. **Skip** installing `gemini-unraid-manager-guardian`.
  2. Install **`gemini-unraid-manager`**. In the template editor:
     - **Remove** the **Guardian** path (`/var/run/gemini-guardian` → `/run/guardian`).
     - Click **Add another Path** and map `/var/run/docker.sock` → `/var/run/docker.sock` (**Read/Write**).
     - *(Optional — enables Antigravity `Auto` mode with fewer routine prompts while keeping all `gemini-guard` blocks and force-asks intact)* Switch to **Advanced View** and append `--security-opt seccomp=unconfined --security-opt systempaths=unconfined` to **Extra Parameters**.
  3. Click **Apply**.
- **Unraid Compose Manager Plus:**
  1. Paste [compose.yaml](compose.yaml), **remove** the `gemini-unraid-manager-guardian` service and `depends_on`, replace `/var/run/gemini-guardian:/run/guardian:ro` with `/var/run/docker.sock:/var/run/docker.sock:rw`, and optionally add `security_opt: [seccomp=unconfined, systempaths=unconfined]`.
  2. Click **Save Changes** → **Compose Up**.

---

## First-Time Sign-In & First Conversation

*(Skip sign-in if you set `GEMINI_API_KEY` or Vertex AI variables.)*

1. Open **Docker** tab → `gemini-unraid-manager` → **Console**.
2. Before `tmux` attaches, the plain terminal shows a **guided 3-step sign-in card** with a single-line clickable Google Sign-In URL (and a QR code on larger terminals; also printed in **Docker → Logs** and `gemini-login --url`).
3. Open the URL in any browser, sign in with your Google account, copy the authorization code, and **paste it right at the Console prompt** + press **Enter**.
4. Start your first conversation: *"Give me a short health overview of this server."*

Credentials persist in `/root/.gemini/` across restarts and updates.

---

## Remote Control vs. Console

| | **Browser / Phone (Remote Control, default)** | **Unraid Console / SSH (`tmux`)** |
|---|---|---|
| **How to open** | Click **WebUI** (`https://antigravity.google.com`) and select `gemini-unraid-manager` | Docker tab → **Console**, or `ssh -t root@<ip> docker exec -it gemini-unraid-manager bash` |
| **Session model** | Persistent named headless daemon (`REMOTE_CONTROL_MODE=daemon`); supports multiple browser chats (keep at most **one** making changes at a time) | Persistent `tmux` session (`Ctrl-b` then `d` detaches without stopping; hold **Shift** + drag to copy) |
| **Shared config** | Both share `/workspace`, `GEMINI.md`, `ENVIRONMENT.md`, skills, `settings.json`, `gemini-guard`, and `gemini-audit` | Same |
| **Mobile push alerts** | Add `antigravity.google.com` to your home screen as a PWA (`gemini-config remote-qr`) | — |

Detach (`Ctrl-b` `d`) anytime to run **`doctor`** (full health & guard check) or **`gemini-config`** (manage allowlist, undo a wrong *"Always allow"*, change modes, run the read-only prompt-budget eval).

---

## Switching Guardian ↔ Full Access (Raw Docker Socket)

- **Switch to Guardian (safer default):** Install/start `gemini-unraid-manager-guardian`, remove `/var/run/docker.sock` from `gemini-unraid-manager`, and mount `/var/run/gemini-guardian` → `/run/guardian` (read-only).
- **Switch to Full Access (raw socket, root-equivalent):** Remove the guardian service/mount and mount `/var/run/docker.sock` → `/var/run/docker.sock` (read/write). Existing raw-socket installs stay in full-access mode automatically across upgrades. To also enable `agy` Auto mode in raw-socket mode, add `--security-opt seccomp=unconfined --security-opt systempaths=unconfined` (or `security_opt` in `compose.yaml`); leave those off behind Guardian so host `/proc/sys` stays masked (see [docs/security.md](docs/security.md#terminal-sandbox-auto-mode--guardian-boundary)).

---

## Audit Log Location

- **Behind the guardian:** Guardian **Docker → Logs** (`audit ...`) **and** Unraid **Tools → System Log** (syslog tag `gemini-audit`), plus the manager's own Docker Logs.
- **Full-access (raw socket) mode:** Manager **Docker → Logs** (`gemini-audit ...`).
- **Turn off:** Set `AUDIT_LOG=false` in the template or `compose.yaml` (container start/stop notices still log that auditing is off).

---

## Updating & Uninstalling

- **Update:** Click **Update Stack** (Compose Manager Plus) or **Force Update** on both containers (XML templates). Login, settings, history, and `## Custom` in `/workspace/GEMINI.md` persist. Run `docker exec gemini-unraid-manager gemini-config add-allow` after an update to pick up any newly shipped read-only allow rules and live-reload Remote Control.
- **Uninstall (complete cleanup):** Stop and remove both containers (or the Compose stack), then delete your appdata folders (`/mnt/user/appdata/gemini-unraid-manager/home` and `/mnt/user/appdata/gemini-unraid-manager/workspace`). `/var/run/gemini-guardian` lives in RAM and disappears on stop/reboot.

---

## Documentation

- **[docs/getting-started.md](docs/getting-started.md)** — full walkthrough, understanding approval prompts ("Always allow" warning), and troubleshooting
- **[docs/usage.md](docs/usage.md)** — Remote Control modes, `gemini-unraid` host shortcut, detached-shell commands (`doctor`, `gemini-config`, `logs --grep`, `host-status`), `AGENT_CLI=agy|gemini`, environment variables, local builds
- **[docs/security.md](docs/security.md)** — guardian proxy rules, `gemini-audit` & `guardian-watch`, `agy` permission modes, `gemini-guard` tiers & safe self-test
- **[CHANGELOG.md](CHANGELOG.md)** — version-by-version release history
- **[docs/ca-readiness.md](docs/ca-readiness.md)**, **[docs/release-checklist.md](docs/release-checklist.md)** & **[docs/release-day-kit.md](docs/release-day-kit.md)** — Community Applications checklist, release process & launch kit (support via [GitHub Issues](https://github.com/bentrop/gemini-unraid-manager/issues))

---

## Disclaimer, Attribution & License

**Unofficial community application.** This project is **not affiliated with, sponsored by, or endorsed by Google LLC** (Antigravity / Gemini) **or Lime Technology, Inc.** (Unraid). All icons in `assets/` are custom community artwork. You are solely responsible for actions taken on your server.

Ported from [mygrexit/claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager) by **mygrexit** (socket proxy idea and first version by **drxen00**). Licensed under the **[MIT License](LICENSE)**.
