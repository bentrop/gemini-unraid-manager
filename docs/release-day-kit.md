# Release-Day Kit (`v0.5.0` & Community Applications Submission)

Everything needed on release day to publish `v0.5.0`, open the Unraid Forums support thread, run a 5-minute post-release smoke test, and submit to Community Applications (**[https://ca.unraid.net](https://ca.unraid.net)**).

---

## 1. Ready-to-Paste Unraid Forums Support Thread

Post in **Unraid Forums → Docker Containers → App Support** (title suggestion: `[Support] Gemini Unraid Manager (Antigravity CLI / Gemini CLI)`):

```markdown
### Gemini Unraid Manager (Unofficial Community App)

An AI system administrator for Unraid running Google's **Antigravity CLI (`agy`, default)** or **Gemini CLI (`@google/gemini-cli`)** inside a persistent container — usable from any browser or phone via Antigravity Remote Control (`https://antigravity.google.com`) or directly in the Unraid Docker Console.

**Not sure which CLI to choose?** Stick with the default **`agy`** (Antigravity CLI). It works with personal Google AI Pro / Ultra accounts via a one-time Google sign-in and includes browser/phone Remote Control out of the box. You only need `AGENT_CLI=gemini` if you specifically want `@google/gemini-cli` with a `GEMINI_API_KEY` or Google Cloud Vertex AI.

> **Disclaimer & Attribution:** This is an **unofficial community app** for experienced Unraid users — not affiliated with or endorsed by Google LLC or Lime Technology (Unraid). It is a community fork/port of [mygrexit/claude-unraid-manager](https://github.com/mygrexit/claude-unraid-manager) (socket-proxy concept and original guardian by `drxen00`), using custom community artwork and published under the MIT license.

---

### Safety Model (in 5 lines)

1. **Guardian companion by default:** `gemini-unraid-manager-guardian` holds the Docker socket and exposes only a filtered allowlist (list, logs, stats, start, stop, restart) plus a fixed read-only `host-status` scan. Container inspect (environment variables/passwords), `exec`, `run`, `rm`, and raw host commands are refused.
2. **Minimal mounts:** `/boot` is mounted read-only, no user shares are mounted by default, and sensitive config/credential files under `/root` are kept `0600`/`0700`.
3. **Human approval before changes:** `toolPermission` defaults to `request-review` (safe read-only checks run quietly; commands, writes, and changes ask for confirmation with a plain-English explanation).
4. **Hard guardrails (`gemini-guard`):** Disk wipes (`mkfs`, `wipefs`, `shred`, `blkdiscard`, `zpool destroy`, partition editors), mount-root `rm`, and guardrail tampering are blocked outright; output redirects to files, credential/SSH/`git config` edits, archive extractions into sensitive paths, plugin/SMART changes, and self-rule edits always force an approval prompt.
5. **Audit log (`gemini-audit`):** Every tool call is logged (secret-redacted, no file contents or command output) to Docker Logs and — in Guardian mode — to the guardian's log and Unraid's System Log (`Tools -> System Log`).

---

### Quick Install (Community Applications)

1. Install **`gemini-unraid-manager-guardian`** first, enable **Autostart**, and drag it **above** `gemini-unraid-manager` in the Docker tab.
2. Install **`gemini-unraid-manager`**. Adjust the two appdata paths if yours is not `/mnt/user/appdata`. Leave `AGENT_CLI=agy` unless you specifically need `gemini`.
3. Open **Docker tab → `gemini-unraid-manager` → Console**. A 3-step onboarding card prints a single-line Google Sign-In URL (also shown in **Docker Logs**). Open it in any browser, sign in, copy the code, and paste it directly into the Console prompt. (Press `Ctrl-b` then `d` to detach while keeping it running.)
4. Click **WebUI** (`https://antigravity.google.com`) from any desktop or phone browser and pick **`gemini-unraid-manager`**.

Full documentation:
- Repo & README: https://github.com/bentrop/gemini-unraid-manager
- Getting Started: https://github.com/bentrop/gemini-unraid-manager/blob/main/docs/getting-started.md
- Security & Switching Modes (Guardian vs Raw Socket): https://github.com/bentrop/gemini-unraid-manager/blob/main/docs/security.md

---

### Known Limitations

- **Guardian mode vs full host access:** By design, `host ...` commands and `docker inspect` / `docker exec` are unavailable behind the guardian. If you explicitly want full root host access, see *Switching to Raw Socket* in the README.
- **No Unraid USB/array auto-repair magic:** Treat the agent like a junior sysadmin — read every approval prompt before clicking approve, and avoid clicking "Always allow" on broad prefixes like `host` or `docker`.
- **`host-status` wakes spun-down disks:** Because it queries SMART health, run it when diagnosing rather than on a tight schedule.
- **Remote Control requires `AGENT_CLI=agy`:** Google's `https://antigravity.google.com` Remote Control is an Antigravity CLI feature; `AGENT_CLI=gemini` works via Console / SSH only.

---

### Reporting Bugs / Asking for Help

Please include:
1. Your Unraid version and whether you are running **Guardian mode** (default) or **Raw Docker socket** mode.
2. The output of:
   ```bash
   docker exec gemini-unraid-manager doctor --plain
   ```
   *(Double-check before posting that no personal API keys, OAuth codes, or private host details are included — `doctor` does not print secrets, and audit logs redact them best-effort, but always review logs before sharing.)*
3. Relevant lines from **Docker tab → Logs** (both `gemini-unraid-manager` and `gemini-unraid-manager-guardian`, if used).

GitHub Issues: https://github.com/bentrop/gemini-unraid-manager/issues
```

---

## 2. Exact Steps to Promote `v0.5.0-rc.2` → `v0.5.0`

After soaking `v0.5.0-rc.2` and creating the forum support thread above (copy its URL as `FORUM_URL`):

1. **Update both templates in `templates/`:**
   - In `templates/gemini-unraid-manager.xml` and `templates/gemini-unraid-manager-guardian.xml`:
     - Change `<Repository>ghcr.io/bentrop/gemini-unraid-manager:beta</Repository>` → `<Repository>ghcr.io/bentrop/gemini-unraid-manager:latest</Repository>`.
     - Delete the `<Beta>true</Beta>` line.
     - Change `<Support>https://github.com/bentrop/gemini-unraid-manager/issues</Support>` → `<Support>FORUM_URL</Support>`.
     - Add a `### 0.5.0` heading at the top of `<Changes>`.
2. **Sync root XML templates (CI enforces byte-identical copies):**
   ```bash
   cp templates/gemini-unraid-manager.xml unraid-template.xml
   cp templates/gemini-unraid-manager-guardian.xml unraid-template-guardian.xml
   ```
3. **Update `ca_profile.xml` and `CHANGELOG.md`:**
   - Uncomment `<Forum>` in `ca_profile.xml` and set it to `FORUM_URL`.
   - Add `## [0.5.0] - YYYY-MM-DD` in `CHANGELOG.md`.
4. **Commit, push `main`, and verify CI is 100% green BEFORE tagging:**
   ```bash
   git add templates/ unraid-template.xml unraid-template-guardian.xml ca_profile.xml CHANGELOG.md
   git commit -m "Release v0.5.0: switch CA templates to :latest and add forum support link"
   git push origin main
   gh run watch -R bentrop/gemini-unraid-manager --exit-status
   ```
5. **Tag and push `v0.5.0`:**
   ```bash
   git tag -a v0.5.0 -m "v0.5.0: initial Community Applications release"
   git push origin v0.5.0
   gh run watch -R bentrop/gemini-unraid-manager --exit-status
   ```
   CI automatically publishes `ghcr.io/bentrop/gemini-unraid-manager:latest`, `:0.5.0`, `:0.5`, and creates the non-prerelease GitHub Release.

---

## 3. 5-Minute Post-Release Smoke Test

Run this right after `v0.5.0` finishes publishing (before submitting at `ca.unraid.net`):

1. **Fresh template pull:** Install `gemini-unraid-manager-guardian` (`:latest`) and `gemini-unraid-manager` (`:latest`) from the XML templates (into temporary appdata folders if testing next to an existing install).
2. **Startup logs:** Confirm `gemini-unraid-manager-guardian` logs `Docker API filtered at /guardian/docker.sock...` and `gemini-unraid-manager` logs `Guardian proxy`, `Boot flash: ro`, and `Audit : on (Docker logs + guardian/Unraid syslog)`.
3. **Sign-in:** Open Console, follow the 3-step sign-in card, confirm `Remote Control daemon started`.
4. **Diagnostics:** Run `docker exec gemini-unraid-manager doctor` → confirm `All checks passed` (0 FAILs, `Sensitive file permissions: private`, `7/7 checks passed`).
5. **One read-only question:** In WebUI (`https://antigravity.google.com`), ask *"Give me a brief health overview of this server."* Confirm it answers with 0 approval prompts and logs the calls in Unraid **Tools → System Log**.

---

## 4. Submitting to Community Applications (`https://ca.unraid.net`)

1. Verify all boxes in [`docs/ca-readiness.md`](ca-readiness.md) are checked.
2. Go to **[https://ca.unraid.net](https://ca.unraid.net)** and sign in.
3. Submit repository URL: `https://github.com/bentrop/gemini-unraid-manager`.
   - CA reads `ca_profile.xml` at repo root and discovers both templates in `templates/`.
4. Confirm the automated CA template validator passes with zero errors (icon HTTPS check, `<TemplateURL>`, `<Support>`, `<Category>`, `<Overview>`).
5. Watch the Unraid Forums support thread and GitHub Issues for feedback from early CA installers.
