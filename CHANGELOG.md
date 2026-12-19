# Changelog

All notable changes to `gemini-unraid-manager` are documented here.

## 0.6.0 (2026-12-19)

Initial **Unraid Community Applications** release following multi-day soak testing of `v0.5.3` (support via [GitHub Issues](https://github.com/bentrop/gemini-unraid-manager/issues)).

- **Clean single-repo Community Applications layout:** Removed duplicate root `unraid-template*.xml` copies so `ca.unraid.net`'s recursive XML scanner sees only `ca_profile.xml` and the two canonical templates under `templates/` (enforced in CI, with `tests/proxy-acceptance.sh` updated to read `templates/gemini-unraid-manager-guardian.xml`).
- **Clearer Unraid installation & CLI guidance:** Expanded `README.md`, `docs/getting-started.md`, `docs/usage.md`, `compose.yaml`, and the manager XML template with explicit step-by-step Unraid instructions for installing both **with Guardian mode (recommended default)** and **without Guardian mode (opt-in raw Docker socket)**, and clearly marked `AGENT_CLI=gemini` as experimental and untested (stick with default `agy`).

## 0.5.3 (2026-12-14)

Runtime and evaluation token-optimization release (Community Applications target remains `v0.6.0`; support is via [GitHub Issues](https://github.com/bentrop/gemini-unraid-manager/issues)).

- **Slimmer always-loaded prompt context (~56% smaller `base.md`):**
  - Trimmed `gemini-md/base.md` from `13,242` bytes to `5,791` bytes (~1,860 fewer tokens on every turn) and `gemini-md/snippets/docker-proxy.md` from `2,171` bytes to `1,276` bytes while keeping every safety rule, permission guideline, untrusted-content check, and security boundary intact.
  - Moved occasional reference sections (mounting unmounted shares, `host` `nsenter` details, Unraid GUI/XML compatibility, `/boot/config/` persistence model, and `notify` syntax) into a new on-demand 5th Agent Skill (`skills/unraid-host-reference/SKILL.md`), loaded only when relevant.
  - Tightened CI checks to enforce `base.md < 6,500` bytes and generated `GEMINI.md < 10,000` bytes, and updated `docs/usage.md` with runtime token-saving tips.
- **Expanded Auto-mode read-only fast paths (`gemini-guard`):**
  - Extended `is_ro_external_cmd` to bypass the empty sandbox up front for all remaining shipped read-only external allowlist commands (`docker images`, `docker image inspect`, `host btrfs device stats`, `host mdcmd status`, `host virsh list/dominfo/domstate/net-list`, `host du/ls/dmesg`, `host smartctl -A/--scan/--scan-open`, `host hdparm -C/-I`, and `host ip addr/route/link`), avoiding doomed sandbox attempts and 3–11 s Auto-reviewer LLM round-trips.
  - Added explicit negative guards before matching so mutating variants (`host ip add/del/set/...`, `host dmesg -c/-C/--clear`, and `git -c/--config-env/--exec=`) never fast-path.
- **Fast 3-task `--smoke` prompt-budget eval:**
  - Added `--smoke` (`health`, `logs`, `disks`) to `tests/prompt-budget.sh`, `doctor --prompt-budget --smoke`, and `gemini-config eval --smoke` (~3× fewer eval tokens on routine patch checks; menu option `9` defaults to `[S/f]`).
- **Modular test suite (`tests/suites/`):** Split `tests/run.sh` into five sourced suites (`tests/suites/01-scanner.sh` through `tests/suites/05-auto-and-eval.sh`) and added regression coverage for the new fast paths and `--smoke` CLI flags.

## 0.5.2 (2026-12-14)

Bug-fix and reliability release following live soak testing of `v0.5.1` (Community Applications target remains `v0.6.0`; support is via [GitHub Issues](https://github.com/bentrop/gemini-unraid-manager/issues)).

- **Remote Control TURN relay watchdog & pending-approval inspection:**
  - **`agy-remote-daemon`:** Tracks `agy` CLI log byte offsets and watches for repeated `turnc ... broken pipe` / `Fail to refresh permissions` errors (default threshold: `3`, cooldown: `300` s). Automatically recycles `agy remote-control serve` without unregistering or losing conversation history, clears stale remote pending markers, and logs one clear line when recovering (or `relay-degraded` when blocked by firewall/cooldown).
  - **`gemini-audit` & `gemini-config pending [--cancel]`:** Tracks in-flight and guard-prompted tool calls in RAM (`/dev/shm/gemini-audit/pending/`) so `gemini-config pending` shows which session is waiting for approval and why, and `gemini-config pending --cancel` clears stuck Remote Control prompts and reconnects the relay cleanly without restarting the container or approving pending calls.
  - **`doctor`:** Turns Remote Control `[WARN]` whenever TURN relay errors appear (from `relay-degraded:` state or log offsets) and warns on long-waiting pending approvals.
- **Quote-aware `gemini-guard` redirect/pipe check & `sqlite3 -readonly`:**
  - Replaced naive substring redirect/pipe scanning with a quote-aware shell lexer (respecting single quotes, double quotes, `$'...'`, and escaped `\>`) while preserving inspection of embedded `"$(...)"`, unclosed quotes, `\\>`, and `sh -c` / `bash -c` nested commands. Quoted SQL comparisons such as `host sqlite3 -readonly ... "SELECT ... WHERE Date >= '2026-12-01';"` no longer trigger false redirect prompts.
  - Added `command(host sqlite3 -readonly)` to `agy/settings.json` (and Auto read-only `BypassSandbox` optimization in `gemini-guard`), paired with an explicit `gemini-guard` ask-tier guard against mutating `sqlite3` flags/dot-commands/SQL (`-cmd`, `-init`, `.shell`, `.output`, `.once`, `.save`, `.open`, `ATTACH`, `load_extension()`, `writefile()`).
- **`tests/prompt-budget.sh` & cleanup:**
  - Prints exact denied `read_file(...)` (and `cmd(...)`) target paths right in both `Totals (...)` and `--compare-auto` summary lines (`Read prompts:` / `Command prompts:`).
  - Removed unused `AGY_SHA512` arg from `Dockerfile` and docs (keeping automatic official manifest checksum verification for unpinned latest `agy` builds and clearly documenting `AGY_CLI_DISABLE_AUTO_UPDATE` omission), and kept all `v0.6.0` CA / GitHub Issues docs consistent.

## 0.5.1 (2026-12-14)

Bug-fix release following live verification of `v0.5.0` (Community Applications target remains `v0.6.0`).

- **`gemini-config reset-allow` fixed for `jq 1.6`:** Renamed the `$def` jq variable (`def` is a reserved keyword in Debian Bookworm's `jq 1.6`) to `$shipped`, and added CI smoke checks running every `gemini-config` subcommand and `tests/prompt-budget.sh` inside the built image.
- **`tests/prompt-budget.sh` & read-only Auto bypass:**
  - Raised the default per-task timeout from `120` s to `240` s to accommodate Auto reviewer latency and multi-disk SMART checks, and nudged the `smart` task to prefer `host-status`.
  - Printed live per-task progress on `stderr` and surfaced exact failure reasons (`err: ...`, timeout, last failed step error, or `stderr`) in the `DENIED_ACTIONS / ERROR` column.
  - Added `command(host docker compose ps)` to `agy/settings.json` and extended `gemini-guard`'s Auto read-only `BypassSandbox` optimization to `host smartctl -a/-H/-i/-x/--all/--health/--info/--xall` (including `-n standby`) and `host docker compose ps`.
- **`doctor`:** Lists missing shipped read-only allow rule name(s) inline instead of showing only a count.

## 0.5.0 (2026-12-14)

First stable `:latest` release (supersedes `v0.5.0-rc.1`–`rc.4`; Unraid Community Applications submission targeted for `v0.6.0`). Project support is handled via [GitHub Issues](https://github.com/bentrop/gemini-unraid-manager/issues).

- **Bug fixes & hardening since `v0.5.0-rc.4`:**
  - **`gemini-guard` (`chmod`/`chown -R --reference`):** Do not skip the first target argument when `--reference=` is passed to `chmod -R` / `chown -R`, so `chmod -R --reference=/tmp/ref /mnt/user/appdata` still triggers `force_ask`.
  - **`tests/prompt-budget.sh`:** Keep the temporary `ORIG_SETTINGS` backup on the same filesystem as `settings.json` for true atomic restore across restarts/Interrupts, validate temporary JSON before overwriting, and guard against empty `jq` output on malformed streams.
  - **`guardian-watch`:** Emit one calm `noted` line when `etc/ld.so.cache` and `opt/agy-install/` both change in the same scan instead of repeating tamper alerts.
  - **`healthcheck`:** Stay healthy (`exit 0`) during `agy-remote-daemon`'s brief `SIGHUP` `reloading` window when `agy-remote-daemon` is alive.
- **Templates & Compose switched to `:latest`:** Updated `templates/*.xml`, `unraid-template*.xml`, and `compose.yaml` from `:beta` to `:latest`, removed `<Beta>true</Beta>`, and targeted CA submission in `docs/ca-readiness.md` and `docs/release-day-kit.md` at `v0.6.0`.

## 0.5.0-rc.4 (2026-12-13)

New release candidate (`v0.5.0-rc.3` was not promoted to `v0.5.0`). Project support stays on GitHub Issues (`https://github.com/bentrop/gemini-unraid-manager/issues`), with no Unraid Forums thread.

- **Real sandbox probe, Auto mode & persistent preference:**
  - `entrypoint.sh` now probes both user namespaces and fresh `procfs` mounting (`unshare -U -r -m -p -f --mount-proc true`), writing `ok`, `no-userns`, or `no-procfs` to `/run/agy-sandbox-status` (plus `/run/agy-no-userns` compatibility).
  - **Guardian mode (CA default)** stays safely on `agentMode: ""` (`default` + `request-review`) so host `/proc/sys` and `/proc/sysrq-trigger` remain confined/masked. **Raw-socket** setups that add `--security-opt seccomp=unconfined --security-opt systempaths=unconfined` (or `security_opt` in `compose.yaml`) automatically enable `agentMode: "auto"` out of the box (and legacy v5–v7 `""` migrations auto-upgrade to `auto` when the sandbox probe reports `ok`).
  - Added durable `/root/.gemini/.gum-agent-mode` (`0600`) reconciled on container start so `agy`'s sparse-persistence cleanup never silently flips a user's `agentMode` choice across recreates.
  - Smart Auto optimization in `gemini-guard`: when `SANDBOX_STATUS=ok`, single unchained read-only commands on the shipped Docker/host/logs/git-pull allowlist set `BypassSandbox: true` after all guard checks pass (avoiding redundant sandbox failures and 3–11 s reviewer delays without ever bypassing writes or guard prompts). Also shipped `command(host docker compose ls)` in `agy/settings.json`.
  - Updated `gemini-config agent-mode` (lists `auto`, saves `.gum-agent-mode`, refuses `auto` with the exact fix when sandbox != `ok`) and `doctor` (explicit Terminal Sandbox line, effective vs stored `agentMode` with Auto tip when applicable, and 9/9 dry-run guard self-tests).
- **`gemini-guard` hardening for Auto mode:**
  - Promoted shell startup files (`/root/.bashrc`, `/root/.profile`, `/root/.bash_profile`, `~/.bashrc`, `~/.profile`, `~/.bash_profile`) from `ask` to **`deny`** (matching `/etc/bash.bashrc`), covering both file tools and shell writes/appends (`>>`).
  - Added `force_ask`/`ask` rules for any `docker compose ... down` / `docker-compose down` form, recursive `rm -r`/`-rf`/`--recursive`, `chmod -R`, and `chown -R` outside verified non-symlink `/tmp/` paths (protecting git working trees under `/workspace/`), stopping/killing multiple containers in one command, destructive Git (`git reset --hard`, `git clean -f`, `git push --force`), and `xargs` feeding `touch`, `mkdir`, `ln`, `sponge`, `tar`, `unzip`, `git`, interpreters, and file-modifying verbs.
- **Prompt-budget eval (`tests/prompt-budget.sh`):**
  - Fixed `"command"` normalization (`norm_tool` and `audit_target`) so `doctor --prompt-budget` prints exact denied commands instead of bare `cmd: command`.
  - Added strictly read-only `--mode <default|auto>` and `--compare-auto` options (preserving and restoring `settings.json` safely on exit).
- **Latest CLI builds & `guardian-watch` noise fix:**
  - Switched `Dockerfile` defaults to `GEMINI_CLI_VERSION=latest` and official SHA-512-manifest-verified `agy` builds (removing the ignored `AGY_CLI_DISABLE_AUTO_UPDATE=true` claim).
  - Updated `guardian-watch` so diffs limited to `opt/agy-install/` emit one calm `noted` audit line instead of repeated hourly tamper alerts when `agy` updates itself in container RAM.
- **Support & documentation:**
  - Added `.github/ISSUE_TEMPLATE/bug_report.md` and `config.yml`, removed all Unraid Forums thread links/placeholders across `ca_profile.xml`, `docs/ca-readiness.md`, `docs/release-checklist.md`, `docs/release-day-kit.md`, and `README.md`, and documented raw-socket Auto opt-in vs Guardian `/proc/sys` trade-offs in `docs/security.md` and `compose.yaml`.

## 0.5.0-rc.3 (2026-12-10)

Final release candidate (4 targeted soak-test fixes; promoted as-is to `v0.5.0` once the forum support thread URL is added).

- **Guard (`tar` absolute paths):** `gemini-guard` now catches bundled `-P` flags (`tar -xPf`, `tar -xzPf`), dashless `tar xPf`, and GNU `--absolute-names` abbreviations (`--ab` through `--absolute-names`), while keeping `tar -tPf` silent.
- **Prompt-budget target reporting (`tests/prompt-budget.sh`):** Switched headless runs to `--output-format stream-json` so denied actions correlate `result.denied_actions` (`{"tool":"read_file","display_name":"ReadFile"}`) with `step_update.tool_info.parameters` (same fields as `gemini-audit`) and `stderr` allow hints, printing real paths/commands and never dumping `display_name`.
- **`gemini-config remove-allow` error output:** Fixed `unlock_settings()` (`exec 7>&- 2>/dev/null` had permanently silenced stderr for the rest of the script!) so `remove-allow` on a missing rule now prints `Rule not found`, closest matches (or a pointer to `gemini-config allow-list`), and exits `1` consistently.
- **`doctor` guardian-down messaging:** `guardian` records its actual container name in `$GUARDIAN_DIR/guardian.name` (retained when stopped); when the guardian directory is mounted but unreachable, `doctor` now reports `guardian not reachable` and uses the actual guardian container name on both the Docker and Audit lines instead of hardcoding `gemini-unraid-manager-guardian` or saying `mount guardian`.

## 0.5.0-rc.2 (2026-12-10)

Final release candidate ahead of `v0.5.0` and Unraid Community Applications submission.

- **File permissions & atomic write hardening:**
  - Set `umask 077` at the top of every state-writing script, interactive Console shell (`/etc/bash.bashrc`), spawned CLI session (`gemini-session`), and guardian helper so `docker exec` (which inherits `umask 0000`) never creates world-writable settings, hooks, or backups.
  - Added automatic startup permission repair in `entrypoint.sh` (`0700` on sensitive dirs, `0600` on sensitive config/policy/hook/credential files, `0644` on `*.pub`) with a single summary log line when anything is tightened.
  - Added a `doctor` check flagging any group/world-writable sensitive files (`FAIL`, non-zero exit) or group/world-readable secrets (`WARN`), listing offenders and the fix.
  - Made every config copy, version stamp, backup rotation, Remote Control status file, captured login URL, and guardian RAM state file write atomic (temp file + `[ -s ]`/JSON validation + `chmod 600` + `mv`).
- **`gemini-guard` hardening:**
  - Added credential-file `force_ask`/`ask` protection for write forms of `git config` (`--global`, `--system`, `-f`/`--file`, `set`/`unset`, `credential.*`, `core.hooksPath`/`sshCommand`/`fsmonitor`) while keeping read forms (`--get*`, `--list`, `-l`, `--help`) silent.
  - Added `force_ask`/`ask` protection for archive extraction (`tar -x`, `unzip`, `cpio -i`) into sensitive system, home, or config directories (`/`, `/root`, `~`, `/etc`, `/usr`, `/host/boot`, `~/.gemini`, `~/.ssh`, or `-P`/`--absolute-names`), while keeping `tar -tf` / `unzip -l` silent.
  - Broadened shell startup protection to cover `~/.bashrc`, `~/.profile`, and `~/.bash_profile` in addition to `/root/...`.
- **CLI, prompt-budget & first-run polish:**
  - Updated `tests/prompt-budget.sh` to extract exact denied file paths and commands from nested `.args`/`.input`/`.parameters`/`.toolCall.args` objects (printing e.g. `read_file(/host/boot/config/ident.cfg)` instead of bare `read_file`).
  - Extended `gemini-config add-allow` to accept either no arguments (add missing shipped rules) or one exact custom rule (validated, refuses risky/broad rules, with atomic backup + live reload). Fixed `remove-allow 0` negative-index bug. All CLIs now support accurate `--help` (`exit 0`) and reject unknown/extra arguments (`exit 64`).
  - Added clearer default-`agy` guidance in templates and docs, sharper first-run startup summary, full end-to-end fresh CA-template Guardian verification in CI, and the `v0.5.0` release-day kit (`docs/release-day-kit.md`).

## 0.5.0-rc.1 (2026-12-10)

Release candidate prepared for multi-week Unraid soak testing ahead of Community Applications submission.

- **Guard & audit polish:**
  - Added credential/auth file protection (`force_ask`/`ask`) in `gemini-guard` for both file-mutating tools and shell writes targeting `~/.ssh/*`, `~/.git-credentials`, `~/.gitconfig`, `~/.netrc`, `~/.config/gh/*`, and `~/.docker/config.json`.
  - Added unspoofable `gemini-guard --selftest` mode used by `doctor` so self-tests never emit fake attack alerts into Docker logs or Unraid syslog.
- **Prompt-budget eval & live reload:**
  - Fixed `tests/prompt-budget.sh` to handle object entries in `agy`'s `denied_actions` JSON and report `command` vs `read_file` prompts separately (`--strict` fails on read prompts too).
  - Packaged `tests/prompt-budget.sh` into the image (`/usr/local/share/gemini-unraid-manager/tests/prompt-budget.sh`) with `doctor --prompt-budget` and `gemini-config eval` entry points.
  - Added `"reloading"` state tracking in `agy-remote-daemon` on `SIGHUP` so `doctor` waits briefly instead of issuing a false warning right after `gemini-config add-allow`.
- **Reproducible image & operational hardening:**
  - Pinned `@google/gemini-cli` (`0.73.0`) and SHA-512-verified Antigravity CLI (`1.5.28`) in `Dockerfile`, cleaned build caches, and kept `AGY_CLI_DISABLE_AUTO_UPDATE=true`.
  - Added rolling 3-backup rotation (`.bak`, `.bak.1`, `.bak.2`) for settings and hooks edits in `entrypoint.sh` and `gemini-config`.
  - Added upgrade-path tests (fresh, v0.2.x, v0.3.x) and a fuzz test over every shipped `command(...)` allow rule with redirects and pipes.
- **Community Applications readiness & docs:**
  - Added `ca_profile.xml` and standard `templates/` directory (synchronized with root `unraid-template*.xml` via CI).
  - Tightened `README.md`, added `CHANGELOG.md`, removed stale beta-only upgrade footnotes, and expanded CA & pre-release checklists.

## 0.4.0-beta.1 (2026-12-10)

- **Security (high priority):** `gemini-guard` now forces an approval prompt on output redirections (`>`, `>>`, `&>`, `2>`, `>|`, `<>`, `>(...)`, `tee`, `sponge`, `dd of=`) outside `/dev/null` and `realpath`-verified `/tmp/` paths, plus red-team hardening (`eval`, ANSI-C `$'\x..'`, `perl`/`ruby`/`php`/`lua`/`awk`/heredoc interpreters, `/tmp/` script execution, `find -delete`/`-exec`, `xargs`, `git --output`/`-c`/`--ext-diff`, `dmesg -c`, `docker exec`, expanded `DOCKER_HOSTY`, `.gemini`/`/etc/ld.so.preload`/`~/.jq`/`~/.bashrc` protection, `bash -p` + fixed `PATH`/`HOME`/`MOUNTINFO`).
- **Upstream parity:** Added full audit stack (`gemini-audit`, `guardian-audit` → Unraid syslog, `guardian-watch` 60 s integrity monitor, 3-socket guardian `healthcheck`, `AUDIT_LOG` env switch), expanded disk-wipe & partition-editor block tier (`blkdiscard`, `mkswap`, `badblocks -w`, `nvme`, `hdparm`, `sg_format`/`sg_sanitize`, `cryptsetup`, `sgdisk -o/--clear`, `parted`, `sfdisk`/`fdisk`/`gdisk`, `zfs destroy -r` on whole pools), and always-ask rules for plugins/packages, SMART/`hdparm` settings, and `/proc/<pid>/root`.
- **Usability & ops:** `gemini-config` `allow-list` (flags dangerous broad rules), `remove-allow`, `reset-allow`, and `SIGHUP` live reload of Remote Control; `logs --grep <regex> -i`; `df -hT` disk/flash usage in `host-scan.sh` / `host-status`; expanded `doctor` (generated `GEMINI.md` bytes, expired login detection, live Docker liveness, disk free space, appdata usage, broad allowlist check, audit status); disabled `agy` background auto-updates (`AGY_CLI_DISABLE_AUTO_UPDATE=true`); expanded safe read-only allowlist and added `tests/prompt-budget.sh`.

## 0.3.0-beta.1 – 0.3.0-beta.3 (2026-12-09 – 2026-12-10)

- Guided 3-step Console sign-in card with QR code (`qrencode`), direct auth-code paste, and instant `SIGUSR1` Remote Control wake-up.
- Fast-path non-blocking boot (`generate-gemini-md.sh --quick` + `flock`) and parallelized `host-scan.sh`.
- Added `doctor`, `gemini-config`, 4 shipped Unraid Agent Skills, WebUI link, distinct guardian icon (`assets/icon-guardian.png`), ASCII log dividers, skill `read_file` allow rules, and `base.md` prompt-hygiene + repo-freshness rules.

## 0.2.0-beta.1 – 0.2.0-beta.5 (2026-12-09)

- Ported upstream guardian companion mode (`gemini-unraid-manager-guardian`, `wollomatic/socket-proxy`, `host-status`, proxy-aware `logs` and `host`).
- Switched `agy` default `toolPermission` to `request-review` with sparse-persistence-safe settings merge and Docker user-namespace sandbox bypass (`agentMode: ""` + `BypassSandbox`).
- Added persistent named Remote Control daemon (`agy-remote-daemon`), global `~/.gemini/config/GEMINI.md` symlink, `/workspace/ENVIRONMENT.md` split for 24 KB rule-cap headroom, hardened `healthcheck`, and `GEMINI_DIR=/root/.gemini`.

## 0.1.0-beta.1 – 0.1.0-beta.3 (2026-12-08)

- Initial port of `mygrexit/claude-unraid-manager` supporting both Antigravity CLI (`agy`, default) and Gemini CLI (`@google/gemini-cli`), `xdg-open` OAuth URL capture, automatic Remote Control, Policy Engine defaults, dual-protocol `gemini-guard`, and persistent `tmux` session.
