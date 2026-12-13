# Release-Day Kit (`v0.5.0` & Community Applications Submission)

Everything needed on release day to publish `v0.5.0`, run a 5-minute post-release smoke test, and submit to Community Applications (**[https://ca.unraid.net](https://ca.unraid.net)**). Support is handled via GitHub Issues (**[https://github.com/bentrop/gemini-unraid-manager/issues](https://github.com/bentrop/gemini-unraid-manager/issues)**).

---

## 1. Exact Steps to Promote `v0.5.0-rc.4` → `v0.5.0`

After soaking `v0.5.0-rc.4`:

1. **Update both templates in `templates/`:**
   - In `templates/gemini-unraid-manager.xml` and `templates/gemini-unraid-manager-guardian.xml`:
     - Change `<Repository>ghcr.io/bentrop/gemini-unraid-manager:beta</Repository>` → `<Repository>ghcr.io/bentrop/gemini-unraid-manager:latest</Repository>`.
     - Delete the `<Beta>true</Beta>` line.
     - Keep `<Support>https://github.com/bentrop/gemini-unraid-manager/issues</Support>`.
     - Add a `### 0.5.0` heading at the top of `<Changes>`.
2. **Sync root XML templates (CI enforces byte-identical copies):**
   ```bash
   cp templates/gemini-unraid-manager.xml unraid-template.xml
   cp templates/gemini-unraid-manager-guardian.xml unraid-template-guardian.xml
   ```
3. **Update `CHANGELOG.md`:**
   - Add `## [0.5.0] - YYYY-MM-DD` in `CHANGELOG.md`.
4. **Commit, push `main`, and verify CI is 100% green BEFORE tagging:**
   ```bash
   git add templates/ unraid-template.xml unraid-template-guardian.xml CHANGELOG.md
   git commit -m "Release v0.5.0: switch CA templates to :latest"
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

## 2. 5-Minute Post-Release Smoke Test

Run this right after `v0.5.0` finishes publishing (before submitting at `ca.unraid.net`):

1. **Fresh template pull:** Install `gemini-unraid-manager-guardian` (`:latest`) and `gemini-unraid-manager` (`:latest`) from the XML templates (into temporary appdata folders if testing next to an existing install).
2. **Startup logs:** Confirm `gemini-unraid-manager-guardian` logs `Docker API filtered at /guardian/docker.sock...` and `gemini-unraid-manager` logs `Guardian proxy`, `Boot flash: ro`, and `Audit : on (Docker logs + guardian/Unraid syslog)`.
3. **Sign-in:** Open Console, follow the 3-step sign-in card, confirm `Remote Control daemon started`.
4. **Diagnostics:** Run `docker exec gemini-unraid-manager doctor` → confirm `All checks passed` (0 FAILs, `Sensitive file permissions: private`, `9/9 checks passed`).
5. **One read-only question:** In WebUI (`https://antigravity.google.com`), ask *"Give me a brief health overview of this server."* Confirm it answers cleanly and logs the calls in Unraid **Tools → System Log**.

---

## 3. Submitting to Community Applications (`https://ca.unraid.net`)

1. Verify all boxes in [`docs/ca-readiness.md`](ca-readiness.md) are checked.
2. Go to **[https://ca.unraid.net](https://ca.unraid.net)** and sign in.
3. Submit repository URL: `https://github.com/bentrop/gemini-unraid-manager`.
   - CA reads `ca_profile.xml` at repo root and discovers both templates in `templates/`.
4. Confirm the automated CA template validator passes with zero errors (icon HTTPS check, `<TemplateURL>`, `<Support>`, `<Category>`, `<Overview>`).
5. Watch GitHub Issues (`https://github.com/bentrop/gemini-unraid-manager/issues`) for feedback from early CA installers.
