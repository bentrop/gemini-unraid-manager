# ── the guardian's Docker API filter ─────────────────────────────────────────
# wollomatic/socket-proxy, a static Go binary, pinned by digest. Dependabot
# proposes updates; the proxy acceptance test checks every one.
FROM ghcr.io/wollomatic/socket-proxy:1.14.0@sha256:b9e5b7e320287ea329229c9cbe9c2f78492befe408c4510c6c76cd897696fa88 AS socket-proxy

# ── runtime ──────────────────────────────────────────────────────────────────
# Supports both Antigravity CLI (agy, default) and Gemini CLI (@google/gemini-cli),
# selectable at runtime via AGENT_CLI=agy|gemini.
# Node.js is included for @google/gemini-cli and also enables `npx`-based MCP servers.
FROM node:22-bookworm-slim

# Pinned CLI versions for reproducible builds (see docs/release-checklist.md to bump):
#   npm view @google/gemini-cli version
#   curl -fsSL https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json
# Pass --build-arg AGY_URL="" to fetch the latest agy via install.sh instead.
ARG GEMINI_CLI_VERSION=0.73.0
ARG AGY_VERSION=1.5.28
ARG AGY_URL=https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.28-5974023193100288/linux-x64/cli_linux_x64.tar.gz
ARG AGY_SHA512=011437903a2f6ecd91e7ad84730a8601429ae143efdbd3ffe1878147674bd5d083a692d6af5324dd85bb81806d7e78deacf0b97b2cb24e5a75711699597ebc11

# Docker CLI only (Debian's docker.io would pull in dockerd, containerd, runc).
# The real CLI sits behind a small wrapper (docker-wrapper → /usr/local/bin/docker)
# that picks the guardian or the raw socket from the mounts.
COPY --from=docker:28-cli /usr/local/bin/docker /usr/local/libexec/docker-cli
COPY --from=socket-proxy /socket-proxy /usr/local/bin/socket-proxy

RUN apt-get update && apt-get install -y --no-install-recommends \
      tini tmux git curl ca-certificates openssh-client \
      ripgrep jq procps socat unzip xz-utils qrencode \
    && apt-get clean && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Install pinned Gemini CLI (@google/gemini-cli) and clear npm caches.
RUN npm install -g --no-audit --no-fund "@google/gemini-cli@${GEMINI_CLI_VERSION}" \
    && npm cache clean --force \
    && rm -rf /root/.npm /tmp/* \
    && gemini --version

# Install pinned, SHA-512-verified Antigravity CLI (agy) into /opt/agy-install
# (outside /root, which Unraid bind-mounts at runtime) and link /usr/local/bin/agy.
RUN mkdir -p /opt/agy-install/.local/bin \
    && if [ -n "$AGY_URL" ]; then \
         curl -fsSL -o /tmp/agy.tar.gz "$AGY_URL" \
         && if [ -n "$AGY_SHA512" ]; then echo "${AGY_SHA512}  /tmp/agy.tar.gz" | sha512sum -c -; fi \
         && tar -xzf /tmp/agy.tar.gz -C /tmp antigravity \
         && install -m 0755 /tmp/antigravity /opt/agy-install/.local/bin/agy \
         && rm -f /tmp/agy.tar.gz /tmp/antigravity; \
       else \
         curl -fsSL https://antigravity.google/cli/install.sh | HOME=/opt/agy-install bash \
         && rm -rf /opt/agy-install/.cache; \
       fi \
    && AGY_BIN=$(find /opt/agy-install \( -type f -o -type l \) -name agy | head -1) \
    && test -n "$AGY_BIN" \
    && AGY_REAL=$(readlink -f "$AGY_BIN") \
    && test -x "$AGY_REAL" \
    && ln -sf "$AGY_REAL" /usr/local/bin/agy \
    && agy --version

# Ship the base GEMINI.md, snippets, host scan, skills, policies, agy configs, eval, generator and helpers inside the image.
COPY gemini-md/            /usr/local/share/gemini-unraid-manager/gemini-md/
COPY skills/               /usr/local/share/gemini-unraid-manager/skills/
COPY host-scan.sh          /usr/local/share/gemini-unraid-manager/host-scan.sh
COPY policies/             /usr/local/share/gemini-unraid-manager/policies/
COPY agy/                  /usr/local/share/gemini-unraid-manager/agy/
COPY tmux.conf             /usr/local/share/gemini-unraid-manager/tmux.conf
COPY tests/prompt-budget.sh /usr/local/share/gemini-unraid-manager/tests/prompt-budget.sh
RUN chmod +x /usr/local/share/gemini-unraid-manager/tests/prompt-budget.sh
# Interactive shells (Console button, docker exec -it ... bash) attach to the
# agent session. System-wide so it applies regardless of the persisted home.
COPY bashrc                /usr/local/share/gemini-unraid-manager/bashrc
RUN printf '\n' >> /etc/bash.bashrc && cat /usr/local/share/gemini-unraid-manager/bashrc >> /etc/bash.bashrc
COPY settings.json         /usr/local/share/gemini-unraid-manager/settings.json
COPY docker-wrapper        /usr/local/bin/docker
COPY entrypoint.sh generate-gemini-md.sh host boot-mode docker-mode docker-env logs gemini-guard gemini-audit gemini-session gemini-settings-merge gemini-login gemini-config doctor xdg-open agy-remote-daemon host-status guardian guardian-scan guardian-audit guardian-watch healthcheck /usr/local/bin/
RUN chmod +x /usr/local/bin/docker /usr/local/bin/entrypoint.sh /usr/local/bin/generate-gemini-md.sh \
             /usr/local/bin/host /usr/local/bin/boot-mode /usr/local/bin/docker-mode /usr/local/bin/logs \
             /usr/local/bin/gemini-guard /usr/local/bin/gemini-audit /usr/local/bin/gemini-session /usr/local/bin/gemini-settings-merge \
             /usr/local/bin/gemini-login /usr/local/bin/gemini-config /usr/local/bin/doctor \
             /usr/local/bin/xdg-open /usr/local/bin/agy-remote-daemon \
             /usr/local/bin/host-status /usr/local/bin/guardian /usr/local/bin/guardian-scan \
             /usr/local/bin/guardian-audit /usr/local/bin/guardian-watch /usr/local/bin/healthcheck

# - AGENT_CLI=agy: default for Google AI Pro/Ultra consumer subscriptions; use `gemini` for API key / Vertex AI / Enterprise.
# - AGY_CLI_DISABLE_AUTO_UPDATE=true: keep the container image immutable (updates come from image pulls, not background self-updates).
# - BROWSER=/usr/local/bin/xdg-open: captures clean single-line OAuth URLs for Console & Docker Logs.
# - GEMINI_DIR=/root/.gemini: avoids agy's "Failed to resolve GeminiDir '.gemini': must be an absolute path" startup warning.
# - GEMINI_FORCE_FILE_STORAGE=true: avoids Linux desktop keychain failures inside Docker for gemini-cli.
# - NO_BROWSER=true: prevents headless browser-launch hangs.
ENV AGENT_CLI=agy \
    AGY_CLI_DISABLE_AUTO_UPDATE=true \
    REMOTE_CONTROL=true \
    REMOTE_CONTROL_MODE=daemon \
    BROWSER=/usr/local/bin/xdg-open \
    GEMINI_DIR=/root/.gemini \
    GEMINI_FORCE_FILE_STORAGE=true \
    NO_BROWSER=true \
    TERM=xterm-256color \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

WORKDIR /workspace

# The same image runs as gemini-unraid-manager and as its guardian
# (`guardian`); the check knows both.
# The start period covers a first host scan that spins up sleeping disks.
HEALTHCHECK --interval=30s --timeout=5s --start-period=300s --retries=3 \
  CMD ["/usr/local/bin/healthcheck"]

LABEL org.opencontainers.image.source="https://github.com/bentrop/gemini-unraid-manager" \
      org.opencontainers.image.description="Unofficial Unraid container running Antigravity CLI (agy) or Gemini CLI as an Unraid system manager" \
      org.opencontainers.image.licenses="MIT"

# -s: tini registers as child subreaper. The guardian runs with --pid=host,
# where tini is not PID 1; without it, orphaned scan processes would be
# reparented to the host's init instead of being reaped here. Harmless as PID 1.
ENTRYPOINT ["/usr/bin/tini", "-s", "--"]
CMD ["/usr/local/bin/entrypoint.sh"]
