# Unraid Community Applications (CA) Readiness Checklist

Tracking checklist for submitting `gemini-unraid-manager` and `gemini-unraid-manager-guardian` via the official Unraid CA portal (**[https://ca.unraid.net](https://ca.unraid.net)**).

## 1. Repository structure & XML metadata (CA portal gates)

- [x] **Public, active GitHub repository with OSI license:** Public repo with `LICENSE` (MIT) at repo root.
- [x] **`ca_profile.xml` at repo root:** Present with non-empty `<Profile>`, `<Icon>`, and `<WebPage>` (commented `<Forum>` placeholder ready).
- [x] **Standard `templates/` layout:** `templates/gemini-unraid-manager.xml` and `templates/gemini-unraid-manager-guardian.xml` present and kept byte-identical to root `unraid-template*.xml` (verified in CI).
- [x] **Raw `<TemplateURL>` links:** Both XML templates point directly to `https://raw.githubusercontent.com/bentrop/gemini-unraid-manager/main/templates/...`.
- [x] **All required CA fields populated & validated in CI:** `<Name>`, `<Repository>`, `<Registry>`, `<Network>`, `<Shell>`, `<Privileged>`, `<Support>`, `<Project>`, `<ReadMe>`, `<License>`, `<Category>`, `<Requires>`, `<Overview>`, `<Changes>`, `<Icon>`, `<WebUI>`, and `<Config>` descriptions.
- [x] **No environment variables in `<ExtraParams>`:** Verified in CI (`--hostname`, `--memory`, `--pids-limit`, `--pid=host`, `--restart` only).
- [x] **`<Privileged>true</Privileged>` explained on guardian:** `<Overview>` clearly documents why privileged + `--pid=host` is needed (host scan and file integrity watcher only; Docker proxy drops all capabilities and runs with `--network none`).
- [ ] **Unraid Forums support thread (manual — maintainer action):** Create a dedicated support thread in the Unraid Forums (*Docker Containers / App Support*) using the ready-to-paste template in [`docs/release-day-kit.md`](release-day-kit.md), then update `<Support>` in both XML templates and uncomment `<Forum>` in `ca_profile.xml`.
- [ ] **Optional dedicated `unraid-templates` repo (maintainer decision):** Either submit `bentrop/gemini-unraid-manager` directly at `ca.unraid.net`, or mirror `ca_profile.xml`, `templates/`, and `assets/` into a separate `bentrop/unraid-templates` repo and update `<TemplateURL>` / `<Icon>` URLs.

## 2. Icons, branding & attribution

- [x] **Custom 512×512 PNG icons over HTTPS:** `assets/icon.png` (manager) and `assets/icon-guardian.png` (guardian).
- [x] **Unofficial community app & trademark notice:** `README.md`, `ca_profile.xml`, `Dockerfile`, and both templates explicitly state that this is an unofficial community app using custom artwork, not affiliated with or endorsed by Google LLC or Lime Technology.
- [x] **Upstream attribution intact:** Credits `mygrexit/claude-unraid-manager` (and `drxen00`) in `README.md`, `LICENSE`, `ca_profile.xml`, and both templates.

## 3. Safe defaults, reproducibility & resource limits

- [x] **Guardian mode by default:** Templates and `compose.yaml` default to `/var/run/gemini-guardian` → `/run/guardian:ro`.
- [x] **Safe mounts & audit on by default:** `/boot` → `/host/boot:ro`, no user shares mounted, `AUDIT_LOG=true`, `toolPermission: "request-review"`, `gemini-guard` + `gemini-audit` active.
- [x] **Resource limits set:** Manager capped at `6g` RAM / `2048` PIDs; guardian capped at `128m` RAM.
- [x] **Pinned CLI versions & disabled auto-update:** `@google/gemini-cli` (`0.73.0`) and SHA-512-verified `agy` (`1.5.28`) pinned in `Dockerfile`, with `AGY_CLI_DISABLE_AUTO_UPDATE=true`.
- [ ] **Switch from `:beta` to `:latest` (after soak test):** Once the `v0.5.0-rc.2` soak test completes, follow [`docs/release-day-kit.md`](release-day-kit.md) to publish `v0.5.0`, update `<Repository>` in both templates from `:beta` to `:latest`, and remove `<Beta>true</Beta>`.

## 4. Real-world soak & verification before submitting at `ca.unraid.net`

- [ ] **Day-to-day soak test on Unraid** (`v0.5.0-rc.2`, raw-socket upgrade + normal usage).
- [ ] **Guardian + manager fresh install via XML templates** (verify start order, `host-status`, `logs --grep`, `audit.sock` → Unraid syslog, `guardian-watch`, and `host` refusal).
- [ ] **Guardian + manager via Compose Manager Plus** (`compose.yaml`).
- [ ] **Storage variety check** (classic Unraid parity array / XFS / btrfs in addition to ZFS, if available).
- [ ] **Both CLIs verified** (`AGENT_CLI=agy` + `AGENT_CLI=gemini`).
- [ ] **Submit repository at [https://ca.unraid.net](https://ca.unraid.net)** and pass the automated portal validator.
