# ── runtime ──────────────────────────────────────────────────────────────────
# Supports both Antigravity CLI (agy, default) and Gemini CLI (@google/gemini-cli),
# selectable at runtime via AGENT_CLI=agy|gemini.
# Node.js is included for @google/gemini-cli and also enables `npx`-based MCP servers.
FROM node:22-bookworm-slim

# Defaults to latest for both CLIs; pass --build-arg to pin specific versions
# (e.g. --build-arg GEMINI_CLI_VERSION=0.x.y --build-arg AGY_VERSION=1.x.y).
ARG GEMINI_CLI_VERSION=latest
ARG AGY_VERSION=""

# Docker CLI only (Debian's docker.io would pull in dockerd, containerd, runc).
COPY --from=docker:28-cli /usr/local/bin/docker /usr/local/bin/docker

RUN apt-get update && apt-get install -y --no-install-recommends \
      tini tmux git curl ca-certificates openssh-client \
      ripgrep jq procps unzip xz-utils \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Install Gemini CLI (@google/gemini-cli)
RUN npm install -g "@google/gemini-cli@${GEMINI_CLI_VERSION}" \
    && npm cache clean --force \
    && gemini --version

# Install Antigravity CLI (agy) into /opt/agy-install so the binary lives
# outside /root (which Unraid bind-mounts at runtime) and expose it at /usr/local/bin/agy.
RUN mkdir -p /opt/agy-install \
    && if [ -n "$AGY_VERSION" ]; then \
         curl -fsSL https://antigravity.google/cli/install.sh | HOME=/opt/agy-install AGY_VERSION="$AGY_VERSION" VERSION="$AGY_VERSION" bash; \
       else \
         curl -fsSL https://antigravity.google/cli/install.sh | HOME=/opt/agy-install bash; \
       fi \
    && AGY_BIN=$(find /opt/agy-install \( -type f -o -type l \) -name agy | head -1) \
    && test -n "$AGY_BIN" \
    && AGY_REAL=$(readlink -f "$AGY_BIN") \
    && test -x "$AGY_REAL" \
    && ln -sf "$AGY_REAL" /usr/local/bin/agy \
    && agy --version

# Ship the base GEMINI.md, snippets, policies, agy configs, generator and helpers inside the image.
COPY gemini-md/            /usr/local/share/gemini-unraid-manager/gemini-md/
COPY policies/             /usr/local/share/gemini-unraid-manager/policies/
COPY agy/                  /usr/local/share/gemini-unraid-manager/agy/
COPY tmux.conf             /usr/local/share/gemini-unraid-manager/tmux.conf
# Interactive shells (Console button, docker exec -it ... bash) attach to the
# agent session. System-wide so it applies regardless of the persisted home.
COPY bashrc                /usr/local/share/gemini-unraid-manager/bashrc
RUN printf '\n' >> /etc/bash.bashrc && cat /usr/local/share/gemini-unraid-manager/bashrc >> /etc/bash.bashrc
COPY settings.json         /usr/local/share/gemini-unraid-manager/settings.json
COPY entrypoint.sh generate-gemini-md.sh host boot-mode logs gemini-guard gemini-session gemini-settings-merge gemini-login xdg-open /usr/local/bin/
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/generate-gemini-md.sh \
             /usr/local/bin/host /usr/local/bin/boot-mode /usr/local/bin/logs /usr/local/bin/gemini-guard \
             /usr/local/bin/gemini-session /usr/local/bin/gemini-settings-merge \
             /usr/local/bin/gemini-login /usr/local/bin/xdg-open

# - AGENT_CLI=agy: default for Google AI Pro/Ultra consumer subscriptions; use `gemini` for API key / Vertex AI / Enterprise.
# - BROWSER=/usr/local/bin/xdg-open: captures clean single-line OAuth URLs for Console & Docker Logs.
# - GEMINI_FORCE_FILE_STORAGE=true: avoids Linux desktop keychain failures inside Docker for gemini-cli.
# - NO_BROWSER=true: prevents headless browser-launch hangs.
ENV AGENT_CLI=agy \
    REMOTE_CONTROL=true \
    BROWSER=/usr/local/bin/xdg-open \
    GEMINI_FORCE_FILE_STORAGE=true \
    NO_BROWSER=true \
    TERM=xterm-256color \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

WORKDIR /workspace

HEALTHCHECK --interval=30s --timeout=5s --start-period=120s --retries=3 \
  CMD pgrep -f '(^|/)(gemini|agy)( |$)' >/dev/null || exit 1

LABEL org.opencontainers.image.source="https://github.com/bentrop/gemini-unraid-manager" \
      org.opencontainers.image.description="Gemini CLI / Antigravity CLI as an Unraid system manager" \
      org.opencontainers.image.licenses="MIT"

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/usr/local/bin/entrypoint.sh"]
