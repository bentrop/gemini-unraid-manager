# Pre-Release Checklist

Run through this checklist before tagging any release (`vX.Y.Z`, `vX.Y.Z-rc.N`, or `vX.Y.Z-beta.N`):

1. **Check upstream (`mygrexit/claude-unraid-manager`) for drift:**
   - Inspect recent commits on `https://github.com/mygrexit/claude-unraid-manager` since the last sync.
   - Review changes to `claude-guard`, `claude-audit`, `guardian`, `guardian-audit`, `guardian-watch`, `host`, `host-scan.sh`, `logs`, `healthcheck`, `claude-md/base.md`, and templates; decide per change to port, adapt, or skip.
2. **Check & bump pinned CLI versions in `Dockerfile` (when desired):**
   - Gemini CLI: `npm view @google/gemini-cli version` → update `ARG GEMINI_CLI_VERSION`.
   - Antigravity CLI: `curl -fsSL https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json` → update `ARG AGY_VERSION`, `ARG AGY_URL`, and `ARG AGY_SHA512`.
3. **Verify zero personal / server-specific references leaked:**
   - Confirm no private hostnames, share names, custom rule paths, or private repos appear anywhere in the repo.
4. **Update changelog, templates & docs:**
   - Add release notes to `CHANGELOG.md`.
   - Update `<Changes>` in `templates/gemini-unraid-manager.xml` and `templates/gemini-unraid-manager-guardian.xml`, and sync root `unraid-template*.xml` to match byte-for-byte.
   - Keep `README.md`, `docs/getting-started.md`, `docs/usage.md`, and `docs/security.md` aligned with shipped defaults and `--help` output.
5. **Run static checks & unit tests, then verify `main` CI green BEFORE tagging:**
   - `shellcheck` across all scripts (0 warnings).
   - Validate `ca_profile.xml`, `templates/*.xml` (and sync with root `unraid-template*.xml`), `agy/settings.json` (including RE2 regexes), `agy/hooks.json`, and `skills/*/SKILL.md`.
   - Run `bash tests/run.sh` (including guard red-team, redirect, credential, audit, upgrade-path, and allowlist-fuzz tests).
   - Push `main` and confirm all CI jobs (`test`, `build` including smoke + `tests/proxy-acceptance.sh`) pass.
6. **Tag, publish & verify:**
   - Tag `vX.Y.Z[-rc.N|-beta.N]` and push the tag.
   - Verify CI publishes GHCR tags (`:X.Y.Z...`, `:beta` for `-beta`/`-rc`, `:latest` for stable) and creates the GitHub Release.
7. **Live verification on Unraid:**
   - Pull & recreate container(s), then run `docker exec gemini-unraid-manager doctor`.
   - Run `docker exec gemini-unraid-manager doctor --prompt-budget` to verify read-only tasks hit 0 unexpected command prompts.
8. **Final step when graduating from `-rc` to stable for CA submission:**
   - Create Unraid Forums support thread; update `<Support>` in both XML templates and `<Forum>` in `ca_profile.xml`.
   - Change `<Repository>` from `:beta` to `:latest` and remove `<Beta>true</Beta>`.
   - Publish stable tag (e.g. `v0.5.0` or `v1.0.0`) and submit at `https://ca.unraid.net`.
