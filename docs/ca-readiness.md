# Unraid Community Applications (CA) Readiness Checklist

Tracking checklist for submitting `gemini-unraid-manager` and `gemini-unraid-manager-guardian` via the official Unraid CA portal (**[https://ca.unraid.net](https://ca.unraid.net)**).

## 1. Repository structure & XML metadata (CA portal gates)

- [x] **Public, active GitHub repository with OSI license:** Public repo with `LICENSE` (MIT) at repo root.
- [x] **`ca_profile.xml` at repo root:** Present with non-empty `<Profile>`, `<Icon>`, and `<WebPage>`.
- [x] **Standard `templates/` layout (no duplicates):** Only `ca_profile.xml` at repo root and `templates/gemini-unraid-manager.xml` + `templates/gemini-unraid-manager-guardian.xml` exist in the repo (legacy root copies removed; enforced in CI so CA's recursive XML scanner never sees duplicates).
- [x] **Raw `<TemplateURL>` links:** Both XML templates point directly to `https://raw.githubusercontent.com/bentrop/gemini-unraid-manager/main/templates/...`.
- [x] **All required CA fields populated & validated in CI:** `<Name>`, `<Repository>`, `<Registry>`, `<Network>`, `<Shell>`, `<Privileged>`, `<Support>`, `<Project>`, `<ReadMe>`, `<License>`, `<Category>`, `<Requires>`, `<Overview>`, `<Changes>`, `<Icon>`, `<WebUI>`, and `<Config>` descriptions.
- [x] **No environment variables in `<ExtraParams>`:** Verified in CI (`--hostname`, `--memory`, `--pids-limit`, `--pid=host`, `--restart` only).
- [x] **`<Privileged>true</Privileged>` explained on guardian:** `<Overview>` clearly documents why privileged + `--pid=host` is needed (host scan and file integrity watcher only; Docker proxy drops all capabilities and runs with `--network none`).
- [x] **Support channel = GitHub Issues:** `<Support>` in both XML templates and `ca_profile.xml` point to `https://github.com/bentrop/gemini-unraid-manager/issues`, with `.github/ISSUE_TEMPLATE/bug_report.md` ready.
- [x] **Single-repo submission layout chosen:** Submitting `https://github.com/bentrop/gemini-unraid-manager` directly at `ca.unraid.net` with zero duplicate XMLs.

## 2. Icons, branding & attribution

- [x] **Custom 512×512 PNG icons over HTTPS:** `assets/icon.png` (manager) and `assets/icon-guardian.png` (guardian).
- [x] **Unofficial community app & trademark notice:** `README.md`, `ca_profile.xml`, `Dockerfile`, and both templates explicitly state that this is an unofficial community app using custom artwork, not affiliated with or endorsed by Google LLC or Lime Technology.
- [x] **Upstream attribution intact:** Credits `mygrexit/claude-unraid-manager` (and `drxen00`) in `README.md`, `LICENSE`, `ca_profile.xml`, and both templates.

## 3. Safe defaults, reproducibility & resource limits

- [x] **Guardian mode by default:** Templates and `compose.yaml` default to `/var/run/gemini-guardian` → `/run/guardian:ro`.
- [x] **Safe mounts & audit on by default:** `/boot` → `/host/boot:ro`, no user shares mounted, `AUDIT_LOG=true`, `toolPermission: "request-review"`, `gemini-guard` + `gemini-audit` active.
- [x] **Resource limits set:** Manager capped at `6g` RAM / `2048` PIDs; guardian capped at `128m` RAM.
- [x] **Latest verified CLIs on build & guarded Auto mode:** `@google/gemini-cli` (`latest`) and manifest-checksum-verified `agy` (`latest`) fetched cleanly on every build; `guardian-watch` handles in-memory `agy` self-updates cleanly without false tamper noise.
- [x] **Switch from `:beta` to `:latest`:** Templates and `compose.yaml` point to `ghcr.io/bentrop/gemini-unraid-manager:latest`, `<Beta>true</Beta>` removed, published with `v0.5.0`.

## 4. Real-world soak & verification before submitting at `ca.unraid.net` (`v0.6.0` target)

- [x] **Day-to-day soak test on Unraid** (`v0.5.3`, raw-socket Auto mode + upgrades + normal usage verified cleanly).
- [x] **Guardian + manager verification** (real-hardware Guardian soak test on Unraid + automated CI `tests/proxy-acceptance.sh` against the shipped Guardian XML template).
- [x] **CLI guidance clarified** (`AGENT_CLI=agy` verified and recommended for almost everyone; `AGENT_CLI=gemini` clearly documented as experimental and untested).
- [ ] **Publish `v0.6.0` and submit repository at [https://ca.unraid.net](https://ca.unraid.net)** and pass the automated portal validator.
