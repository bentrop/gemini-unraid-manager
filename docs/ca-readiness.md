# Unraid Community Applications (CA) Readiness Checklist

Short tracking checklist of what is in place and what still needs to be completed before submitting `gemini-unraid-manager` (and `gemini-unraid-manager-guardian`) to Unraid Community Applications.

## 1. Template repository & XML metadata

- [ ] **Dedicated template repository (recommended by CA):** Decide whether to host the XML templates in a separate repository (e.g. `bentrop/unraid-templates`, matching upstream's pattern) and update `<TemplateURL>` in both `unraid-template.xml` and `unraid-template-guardian.xml` accordingly.
- [ ] **Unraid Forums support thread:** Create a dedicated support thread on the Unraid Forums and update `<Support>` in both XML templates (currently pointing to GitHub Issues; CA expects an active Unraid Forum support thread for submissions).
- [x] **No environment variables in `<ExtraParams>`:** Verified — `unraid-template-guardian.xml` uses `--pid=host --memory 128m --restart unless-stopped` and `unraid-template.xml` uses `--hostname gemini-unraid-manager --memory 6g --pids-limit 2048` (no `-e` flags; `tini -s` handles subreaping inside the image).
- [x] **`<Privileged>true</Privileged>` explained on guardian:** `unraid-template-guardian.xml` `<Overview>` clearly documents why privileged + `--pid=host` is required (host scan only; socket-proxy runs with zero capabilities and `--network none`).
- [x] **Required fields populated:** `<Name>`, `<Repository>`, `<Registry>`, `<Network>`, `<Shell>`, `<Privileged>`, `<Project>`, `<ReadMe>`, `<License>`, `<Category>`, `<Requires>`, `<Overview>`, `<Changes>`, and `<Config>` descriptions are present and valid XML.
- [ ] **Run CA template validator / Community Applications linter:** Verify both XML files pass Unraid's CA moderation checks without warnings (category spelling `Tools:System`, XML entity escaping, field descriptions, no deprecated tags).

## 2. Icons & branding

- [x] **Primary app icon:** 512×512 transparent PNG at `assets/icon.png`, reachable over public HTTPS (`https://raw.githubusercontent.com/bentrop/gemini-unraid-manager/main/assets/icon.png`).
- [ ] **Distinct guardian icon (optional, nice-to-have):** Currently `unraid-template-guardian.xml` reuses `assets/icon.png`. Adding a distinct shield/badge variant (e.g. `assets/icon-guardian.png`) makes the two containers easier to distinguish in the Unraid Docker tab and CA search results.

## 3. Safe defaults & resource limits

- [x] **Guardian mode by default:** `unraid-template.xml` and `compose.yaml` default to `/var/run/gemini-guardian` → `/run/guardian:ro` instead of mounting the raw Docker socket.
- [x] **No personal shares mounted:** Optional `/appdata` and `/media` paths are empty (XML) or commented out (Compose) and default to `ro`.
- [x] **Flash drive read-only by default:** `/boot` → `/host/boot:ro`.
- [x] **Resource limits set:** Manager capped at `6g` RAM / `2048` PIDs; guardian capped at `128m` RAM.
- [x] **Usable, safe `agy` permission default:** `toolPermission: "request-review"` with `gemini-guard` active on both shell and file-write tools, and sparse-persistence-safe settings merging.

## 4. README & documentation

- [x] **Upfront safety warning & disclaimer:** Clear experienced-user warning, MIT license, and non-affiliation notice (Lime Technology, Google).
- [x] **Upstream attribution intact:** Credits `mygrexit/claude-unraid-manager` (and `drxen00` for the socket proxy architecture) in `README.md`, templates, and `LICENSE`.
- [x] **Split, scannable docs:** Concise `README.md` plus `docs/getting-started.md`, `docs/usage.md`, and `docs/security.md` (including `gemini-guard` self-test and `agy` permission modes).

## 5. Versioning, tags & release hygiene

- [x] **Beta flag matches tag:** Both templates currently point to `ghcr.io/bentrop/gemini-unraid-manager:beta` with `<Beta>true</Beta>`.
- [ ] **Pin CLI versions before leaving beta (decision):** `Dockerfile` currently installs `GEMINI_CLI_VERSION=latest` and `AGY_VERSION=""` (latest) at image build time. Decide whether to pin explicit versions for reproducible stable (`v1.x`) builds once out of beta, or keep rolling latest-at-build-time.
- [ ] **Switch from `:beta` to stable versioned tag / `:latest`:** Once ready for general CA release, publish a non-prerelease semver tag (e.g. `v0.2.0` or `v1.0.0`), update `<Repository>` to `:latest` (or a versioned tag per CA preference), and remove `<Beta>true</Beta>`.
- [ ] **GitHub Releases notes:** Create matching GitHub Releases for published tags so `<Changes>` links have clean release history.

## 6. Real-world test coverage before CA submission

- [ ] **Guardian + manager fresh install via XML templates** on Unraid (verify start order, `host-status`, `logs`, `docker ps`, `docker restart`, and `host` refusal).
- [ ] **Guardian + manager via Compose Manager Plus** (`compose.yaml` two-service stack).
- [ ] **Full-access (raw socket) upgrade path** from an existing install (verify existing `/var/run/docker.sock` mount continues working and `agy` settings merge respects user `toolPermission`).
- [ ] **Storage variety:** Test beyond ZFS pool-only (classic Unraid parity array, btrfs cache pool, XFS disk/pool) to verify `host-scan.sh` and `host-status` output.
- [ ] **Both CLIs verified:** Confirm `AGENT_CLI=agy` (Google sign-in + Remote Control + `request-review` allowlist) and `AGENT_CLI=gemini` (`GEMINI_API_KEY` + Policy Engine) both work cleanly end-to-end.
