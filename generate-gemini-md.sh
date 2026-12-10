#!/bin/bash
# generate-gemini-md.sh — runs on every container start.
# Regenerates the compact "Detected Environment" summary in GEMINI.md and the
# full host inventory in ENVIRONMENT.md while preserving the base rules and
# any user customizations below "## Custom" in GEMINI.md.
#
# Keeping the verbose inventory in ENVIRONMENT.md keeps GEMINI.md well under
# Antigravity's 24,000-byte per-file rule cap so ## Custom is never truncated.
#
# Paths can be overridden through the environment so the script can be
# exercised outside the container (see tests/run.sh).
set -euo pipefail
umask 077

QUICK=false
if [ $# -gt 1 ]; then
  echo "usage: generate-gemini-md.sh [--quick] [--help]" >&2
  exit 64
fi
case "${1:-}" in
  "") ;;
  --quick) QUICK=true ;;
  -h|--help)
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
    exit 0 ;;
  *)
    echo "generate-gemini-md.sh: unknown option '$1' (expected: --quick)" >&2
    exit 64 ;;
esac

DEST_FINAL="${GEMINI_MD_DEST:-/workspace/GEMINI.md}"
ENV_FINAL="${ENVIRONMENT_MD_DEST:-$(dirname "$DEST_FINAL")/ENVIRONMENT.md}"
# Symlink Antigravity CLI's global rules file (~/.gemini/config/GEMINI.md) to
# GEMINI.md so headless Remote Control daemon sessions — which start with no
# active workspace folder — still load the Unraid safety rules, summary, and
# ## Custom section. Using ~/.gemini/config/GEMINI.md (rather than
# ~/.gemini/GEMINI.md) keeps it Antigravity-only so Gemini CLI never
# double-loads the file, and Antigravity deduplicates symlinked paths when
# /workspace is also open (e.g. in tmux). When GEMINI_MD_DEST is overridden
# (tests), skip touching /root unless AGY_GLOBAL_GEMINI_MD is explicitly set.
if [ -n "${AGY_GLOBAL_GEMINI_MD+x}" ]; then
  GLOBAL_LINK="$AGY_GLOBAL_GEMINI_MD"
elif [ "$DEST_FINAL" = "/workspace/GEMINI.md" ]; then
  GLOBAL_LINK="/root/.gemini/config/GEMINI.md"
else
  GLOBAL_LINK=""
fi

# Written next to targets and moved into place at the end: the files can be
# refreshed while the agent runs (see the entrypoint), and it must never
# read half of either file.
DEST="$DEST_FINAL.tmp.$$"
ENV_DEST="$ENV_FINAL.tmp.$$"
trap 'rm -f "$DEST" "$ENV_DEST"' EXIT

SHARE="${GEMINI_MD_SHARE:-/usr/local/share/gemini-unraid-manager}"
BASE="$SHARE/gemini-md/base.md"
SNIP="$SHARE/gemini-md/snippets"
DOCKER_SOCK="${DOCKER_SOCK:-/var/run/docker.sock}"
# Where Docker is (guardian or raw socket), as everywhere in the container.
# shellcheck source=docker-env
. "$(dirname "$0")/docker-env"
# full (raw socket), proxy (filtering socket proxy) or none; see docker-mode.
DOCKER_MODE=$(DOCKER_SOCK="$DOCKER_SOCK" docker-mode 2>/dev/null || echo none)
MARKER_START="## Detected Environment"
MARKER_CUSTOM="## Custom"
NOW_FMT=$(date '+%Y-%m-%d %H:%M')

# ── Write the base rules into GEMINI.md ─────────────────────────────────────
cp "$BASE" "$DEST"

# ── Language setting ─────────────────────────────────────────────────────────
if [ -n "${GEMINI_LANG:-}" ]; then
  cat >> "$DEST" <<EOF

## Language

Respond in ${GEMINI_LANG}, and write your permission explanations in it too. Use English for technical terms (Docker, ZFS, container names, CLI commands).

EOF
fi

# ── Host scan & Docker snapshot (run once, reused for both files) ───────────
SCAN_SCRIPT=$(cat "$SHARE/host-scan.sh")
SCAN=""
get()   { printf '%s\n' "$SCAN" | sed -n "s/^::${1}:://p" | head -1; }
lines() { get "$1" | tr '|' '\n' | sed '/^$/d'; }
csv()   { get "$1" | sed 's/,$//; s/,/, /g'; }

cmds() {
  [ "$DOCKER_MODE" = full ] || return 0
  echo "Commands: $1"
  echo ""
}

GUARDIAN_DIR="${GUARDIAN_DIR:-/run/guardian}"
GUARDIAN_DIR="${GUARDIAN_DIR%/}"
PROXY_DIR=""
case "${DOCKER_HOST:-}" in unix://*/*) PROXY_DIR=$(dirname "${DOCKER_HOST#unix://}") ;; esac
read_guardian_scan() {
  local sock="$GUARDIAN_DIR/scan.sock" wait="${HOST_SCAN_START_WAIT:-30}" _
  [ -d "$GUARDIAN_DIR" ] || return 0
  for _ in $(seq "$wait"); do
    [ -S "$sock" ] && break
    sleep 1
  done
  [ -S "$sock" ] || return 0
  echo fresh | timeout 255 socat -t 250 - "UNIX-CONNECT:$sock" 2>/dev/null || true
}

CONTAINERS=""
CONTAINER_COUNT=0
if [ "$QUICK" = false ] && { [ "$DOCKER_MODE" = proxy ] || [ "$DOCKER_MODE" = full ]; }; then
  if [ "$DOCKER_MODE" = proxy ]; then
    SCAN=$(read_guardian_scan)
    grep -q '^::HOSTNAME::.' <<< "$SCAN" || SCAN=""
  else
    # Bounded like the guardian's scan: a hanging disk must not keep the
    # container from starting.
    SCAN=$(timeout -k 5 150 host sh -c "$SCAN_SCRIPT" 2>/dev/null) || SCAN=""
  fi
  CONTAINERS=$(docker ps -a --format '- {{.Names}} ({{.Image}}, {{.Status}})' 2>/dev/null || true)
  CONTAINER_COUNT=$(printf '%s' "$CONTAINERS" | grep -c . || true)
fi

list_containers() {
  echo "### Containers (${CONTAINER_COUNT} total)"
  echo ""
  if [ -n "$CONTAINERS" ]; then
    printf '%s\n' "$CONTAINERS" | head -40
  fi
  if [ "$CONTAINER_COUNT" -gt 40 ]; then
    echo "- … and $((CONTAINER_COUNT - 40)) more (list truncated; use \`docker ps -a\` for all)"
  fi
  echo ""
  if [ "$DOCKER_MODE" = proxy ]; then
    echo "_Snapshot from container start: names, images and status only. Use \`docker ps -a\` and \`logs <name>\` for current state and details._"
  else
    echo "_Snapshot from container start: names, images and status only. Use \`docker ps -a\`, \`docker inspect <name>\` and \`logs <name>\` for current state and details._"
  fi
  echo ""
}

# ── Pre-compute shared host & mount fields ──────────────────────────────────
VERSION="" HOST="" CPU="" RAM="" UPTIME=""
ZFS_POOLS="" ZFS_DATASETS="" ZFS_ENCRYPTED="" BTRFS="" ARRAY_STATE=""
ARRAY_MDSTATE="" ARRAY_DISKS="" ARRAY_SUMMARY="unknown"
SMART_BAD="" POOLS="" SHARES="" VMS="" VM_COUNT=0
PLUGINS="" USERSCRIPTS="" NETWORK="" SCAN_AT=""

if [ -n "$SCAN" ]; then
  VERSION=$(get VERSION)
  HOST=$(get HOSTNAME)
  CPU=$(get CPU)
  RAM=$(get RAM)
  UPTIME=$(get UPTIME)
  SCAN_AT=$(get SCAN_AT)
  ZFS_POOLS=$(lines ZFS_POOLS)
  ZFS_DATASETS=$(lines ZFS_DATASETS)
  ZFS_ENCRYPTED=$(csv ZFS_ENCRYPTED)
  # Keep only filesystems with a real block device. Unraid's docker.img and
  # libvirt.img are btrfs images on /dev/loop*, not storage.
  BTRFS=$(get BTRFS | tr '|' '\n' | awk '
    BEGIN { RS = ""; FS = "\n" }
    {
      keep = 0
      for (i = 1; i <= NF; i++) if ($i ~ /path \/dev\// && $i !~ /path \/dev\/loop/) keep = 1
      if (keep) for (i = 1; i <= NF; i++) if ($i ~ /Label|Total devices/) print $i
    }')
  ARRAY_STATE=$(get ARRAY_STATE)
  ARRAY_MDSTATE=$(printf '%s' "$ARRAY_STATE" | grep -oP '(?<=mdState=)\w+' || true)
  ARRAY_DISKS=$(printf '%s' "$ARRAY_STATE" | grep -oP '(?<=mdNumDisks=)\d+' || true)
  if [ -n "$ARRAY_MDSTATE" ] && [ "${ARRAY_DISKS:-0}" != "0" ]; then
    ARRAY_SUMMARY="${ARRAY_MDSTATE} (${ARRAY_DISKS} disks)"
  elif [ -n "$ARRAY_MDSTATE" ]; then
    ARRAY_SUMMARY="${ARRAY_MDSTATE} (pool-only, 0 data disks)"
  fi
  SMART_BAD=$(lines SMART | awk -F: 'NF >= 4 && $3 != "PASSED" && $3 != "OK" && $3 != "unknown" { printf "%s%s (%s: %s)", sep, $1, $2, $3; sep = ", " }')
  POOLS=$(csv POOLS)
  SHARES=$(csv SHARES)
  VMS=$(lines VMS)
  VM_COUNT=$(printf '%s' "$VMS" | grep -c . || true)
  PLUGINS=$(get PLUGINS)
  USERSCRIPTS=$(lines USERSCRIPTS)
  NETWORK=$(get NETWORK | tr ',' '\n' | sed '/^$/d; s/^\([^@ ]*\)@[^ ]*/\1/; s/ *$//' \
    | grep -vE '^(veth|vnet|shim-|tunl[0-9]|docker0 |br-[0-9a-f]{12} |virbr)' || true)
fi

MOUNTINFO="${MOUNTINFO:-/proc/self/mountinfo}"
RO_RE='(^|,)ro(,|$)'
mount_mode() {
  awk -v d="$1" -v ro="$RO_RE" '$5 == d { m = ($6 ~ ro || $NF ~ ro) ? "read-only" : "read-write" } END { print m }' "$MOUNTINFO" 2>/dev/null
}
decode_path() {
  printf '%s\n' "$1" | awk '{
    s = $0; out = ""
    while (match(s, /\\[0-7][0-7][0-7]/)) {
      code = substr(s, RSTART + 1, 1) * 64 + substr(s, RSTART + 2, 1) * 8 + substr(s, RSTART + 3, 1)
      out = out substr(s, 1, RSTART - 1) sprintf("%c", code)
      s = substr(s, RSTART + 4)
    }
    print out s
  }'
}
user_mounts() {
  awk -v ro="$RO_RE" -v guardian="$GUARDIAN_DIR" -v proxydir="$PROXY_DIR" '{
    mp = $5
    if (mp == "/" || mp ~ "^/(proc|sys|dev)(/|$)" || mp ~ "^/etc/(hosts|hostname|resolv\\.conf)$" ||
        mp == "/root" || mp ~ "^/root/" || mp == "/workspace" || mp ~ "docker\\.sock$" ||
        mp == guardian || mp == proxydir) next
    print mp, (($6 ~ ro || $NF ~ ro) ? "read-only" : "read-write")
  }' "$MOUNTINFO" 2>/dev/null | tac | awk '!seen[$1]++' | LC_ALL=C sort \
    | awk '{ if (keep != "" && index($1, keep "/") == 1) next; keep = $1; print }'
}

MOUNTS=$(user_mounts || true)
BOOT_MOUNT_MODE=$(mount_mode /host/boot || true)
LOCAL_NETNS=$(readlink /proc/self/ns/net 2>/dev/null || true)
HOST_NETNS=$(get NETNS)
if [ -n "$HOST_NETNS" ] && [ "$HOST_NETNS" = "$LOCAL_NETNS" ]; then
  NET_MODE_KIND="host"
elif [ -n "$HOST_NETNS" ]; then
  NET_MODE_KIND="bridge"
else
  NET_MODE_KIND="unknown"
fi

emit_available_paths() {
  echo "### Available Paths"
  echo ""
  if [ -n "$MOUNTS" ]; then
    echo "| Path | Access | Contents |"
    echo "|------|--------|----------|"
    while read -r raw mode; do
      mp=$(decode_path "$raw")
      items=$( (find "$mp" -mindepth 1 -maxdepth 1 2>/dev/null || true) | wc -l)
      echo "| \`$mp\` | $mode | $items entries |"
    done <<< "$MOUNTS"
  else
    echo "Nothing from the host is mounted besides this container's own data."
  fi
  echo ""
  if [ -n "$SCAN" ]; then
    echo "Shares that appear under **Shares** above but not in this table are not mounted; you cannot read them."
  else
    echo "Host shares that are not in this table are not mounted; you cannot read them."
  fi
}

emit_boot_section() {
  echo ""
  case "$BOOT_MOUNT_MODE" in
    read-write) cat "$SNIP/boot-rw.md" ;;
    read-only)  cat "$SNIP/boot-ro.md" ;;
    *)          cat "$SNIP/no-boot.md" ;;
  esac
}

emit_network_mode() {
  echo ""
  echo "### Network Mode"
  echo ""
  case "$NET_MODE_KIND" in
    host)
      echo "Running in **host** network mode. This container shares the host's network stack:"
      echo "all LAN services, VMs and other containers are reachable directly, and the host's ports are this container's ports." ;;
    bridge)
      echo "Running in **bridge** (or custom) network mode."
      echo ""
      echo "- Outbound connections work normally: the LAN, VMs, other containers' published ports and the internet are reachable (\`ssh user@<vm-ip>\` is fine)."
      echo "- Nothing can connect *into* this container unless a port is published."
      echo "- Containers on macvlan/ipvlan custom networks (e.g. \`br0\`) may be unreachable unless \"Host access to custom networks\" is enabled in Unraid's Docker settings."
      echo ""
      echo "Host networking is only needed when something must reach this container directly." ;;
    *)
      echo "Network mode unknown (host scan unavailable)." ;;
  esac
}

emit_docker_access() {
  if [ "$DOCKER_MODE" = proxy ]; then
    cat "$SNIP/docker-proxy.md"
  elif [ "$DOCKER_MODE" = full ]; then
    cat "$SNIP/docker-socket.md"
  else
    echo "**No Docker access.** Cannot see containers or scan the host."
    echo "Expected: the gemini-unraid-manager-guardian container running, and its directory mounted at \`$GUARDIAN_DIR\` (see the template). Tell the user to check the guardian in the Docker tab."
    if [[ "${DOCKER_HOST:-}" == unix://* ]]; then
      echo ""
      echo "_This was the state when this file was written. If the guardian starts later (at boot it may start after this container), this section is rewritten as soon as it is reachable. Before telling the user Docker is unavailable, run \`docker ps\`: if it works, the guardian is up; use \`host-status\` for the host._"
    fi
    echo ""
  fi
}

emit_scan_missing_notice() {
  if [ "$DOCKER_MODE" = proxy ]; then
    echo ""
    echo "_No host scan: the guardian did not answer (gemini-unraid-manager-guardian not running, or its directory not mounted at \`$GUARDIAN_DIR\`), or its scan failed. System, storage, VM and plugin details are missing. Tell the user to check the guardian in the Docker tab (its log says why); \`host-status\` tries again._"
    echo ""
  else
    echo ""
    echo "_Host scan failed (helper image not available or Docker unreachable), so system, storage, VM and plugin details are missing. Restart the container to retry, or run \`host uptime\` to check._"
    echo ""
  fi
}

# ── 1. Write full inventory to ENVIRONMENT.md ────────────────────────────────
{
  echo "# Detected Environment"
  echo ""
  echo "_Auto-generated on ${NOW_FMT}. Do not edit — refreshed on every container start._"
  echo ""

  emit_docker_access

  if [ "$DOCKER_MODE" = proxy ] || [ "$DOCKER_MODE" = full ]; then
    if [ -z "$SCAN" ]; then
      emit_scan_missing_notice
    else
      echo ""
      echo "### System"
      echo ""
      echo "- **Unraid ${VERSION:-unknown}** | ${CPU:-unknown CPU} | ${RAM:-?} RAM | Hostname: ${HOST:-unknown}"
      echo "- ${UPTIME:-uptime unknown}"
      echo ""
      if [ "$DOCKER_MODE" = proxy ]; then
        echo "_Host details below were scanned at $(date -d "@${SCAN_AT:-0}" '+%Y-%m-%d %H:%M' 2>/dev/null || echo '?') by the guardian. For the current state (with \`zpool status\`, parity check and per-disk status) run \`host-status\`._"
        echo ""
      fi

      echo "### Storage"
      echo ""
      if [ -n "$ZFS_POOLS" ]; then
        echo "**ZFS pools:**"
        echo ""
        echo '```'
        echo "NAME    SIZE   ALLOC  FREE   HEALTH"
        echo "$ZFS_POOLS"
        echo '```'
        echo ""
        if [ -n "$ZFS_DATASETS" ]; then
          echo "Datasets (name, used, avail, mountpoint; first 30):"
          echo ""
          echo '```'
          echo "$ZFS_DATASETS"
          echo '```'
          echo ""
        fi
        if [ -n "$ZFS_ENCRYPTED" ]; then
          echo "Encrypted datasets: ${ZFS_ENCRYPTED}"
          echo ""
        fi
        cmds "\`host zpool status\`, \`host zfs list\`, \`host zpool scrub <pool>\`"
      fi

      if [ -n "$BTRFS" ]; then
        echo "**btrfs volumes:**"
        echo ""
        echo "$BTRFS" | awk '{print "  " $0}'
        echo ""
        cmds "\`host btrfs filesystem show\`, \`host btrfs scrub status <mount>\`, \`host btrfs filesystem usage <mount>\`"
      fi

      if [ -n "$ARRAY_MDSTATE" ] && [ "${ARRAY_DISKS:-0}" != "0" ]; then
        echo "**Unraid array:** ${ARRAY_MDSTATE} (mdNumDisks=${ARRAY_DISKS})"
        echo ""
        cmds "\`host mdcmd status\`"
      elif [ -n "$ARRAY_MDSTATE" ]; then
        # Unraid 7 can run the array service with no data disks at all.
        echo "**Unraid array:** ${ARRAY_MDSTATE} with 0 data disks (pool-only setup; all data lives on pools)."
        echo ""
      else
        echo "**Unraid array:** state unknown (\`mdcmd status\` returned nothing)."
        echo ""
      fi

      if [ -n "$SMART_BAD" ]; then
        echo "**SMART warnings:** ${SMART_BAD}. Tell the user; \`host-status\` shows the counters."
        echo ""
      fi

      if [ -n "$POOLS" ]; then
        echo "**Pools** (from \`/boot/config/pools/\`): ${POOLS} — mounted at \`/mnt/<name>\`"
        echo ""
      fi

      if [ -z "$ZFS_POOLS" ] && [ -z "$BTRFS" ]; then
        echo "No ZFS or btrfs detected. Pools may use XFS (single-device)."
        echo ""
      fi

      if [ -n "$SHARES" ]; then
        echo "**Shares:** ${SHARES}"
        echo ""
      fi
    fi

    list_containers

    if [ -n "$SCAN" ]; then
      if [ -n "$VMS" ]; then
        echo "### Virtual Machines"
        echo ""
        while IFS= read -r entry; do
          vm_name=${entry%:*}; vm_state=${entry##*:}
          echo "- ${vm_name}${vm_state:+ (${vm_state})}"
        done <<< "$VMS"
        echo ""
        cmds "\`host virsh list --all\`, \`host virsh dominfo <vm>\`"
      fi

      if [ -n "$PLUGINS" ]; then
        echo "### Installed Plugins"
        echo ""
        echo "$PLUGINS" | tr ',' '\n' | sed '/^$/d' | sed 's/^/- /'
        echo ""
      fi

      if [ -n "$USERSCRIPTS" ]; then
        echo "### User Scripts"
        echo ""
        SCHEDULE="${USERSCRIPTS_SCHEDULE:-/host/boot/config/plugins/user.scripts/schedule.json}"
        schedule_for() {
          [ -r "$SCHEDULE" ] || return 0
          jq -r --arg f "$1" '
            to_entries[] | select(.key | contains("/scripts/" + $f + "/"))
            | .value
            | if .frequency == "custom" and (.custom // "") != "" then "custom " + .custom
              else (.frequency // "") end
          ' "$SCHEDULE" 2>/dev/null | head -1
        }
        while IFS= read -r entry; do
          folder=${entry%%:*}; rest=${entry#*:}
          display=${rest%%:*}; desc=${rest#*:}
          desc=$(printf '%s' "$desc" | sed 's/<[bB][rR][^>]*>/ /g; s#<[a-zA-Z/!][^>]*>##g; s#<[a-zA-Z/!][^>]*$##;
            s/&nbsp;/ /g; s/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&#0*39;/'"'"'/g; s/&amp;/\&/g;
            s/  */ /g; s/^ *//; s/ *$//')
          sched=$(schedule_for "$folder")
          line="- ${display}"
          [ -n "$desc" ] && line="${line} — ${desc}"
          [ -n "$sched" ] && line="${line} [${sched}]"
          echo "$line"
        done <<< "$USERSCRIPTS"
        echo ""
        echo "Scripts live in \`/host/boot/config/plugins/user.scripts/scripts/<folder>/script\`; the schedule is in \`/host/boot/config/plugins/user.scripts/schedule.json\`."
        echo ""
      fi

      if [ -n "$NETWORK" ]; then
        echo "### Host Network Interfaces"
        echo ""
        echo "$NETWORK" | awk '{print "- " $0}'
        echo ""
        if [ "$DOCKER_MODE" = full ]; then
          echo "Docker and libvirt networks are not listed; use \`docker network ls\` and \`host virsh net-list\`."
        else
          echo "Docker and libvirt networks are not listed (the proxy refuses \`docker network ls\`)."
        fi
        echo ""
      fi
    fi
  fi

  emit_available_paths
  emit_boot_section
  emit_network_mode
} > "$ENV_DEST"

# ── 2. Write compact summary to GEMINI.md ────────────────────────────────────
{
  echo ""
  echo "$MARKER_START"
  echo ""
  echo "_Auto-generated on ${NOW_FMT}. Full host inventory (containers, pools/datasets, VMs, plugins, user scripts, network interfaces) is in \`${ENV_FINAL}\` — read it when you need details, or run live commands (\`docker ps\`, \`host-status\`)._"
  echo ""

  emit_docker_access

  if [ "$QUICK" = true ]; then
    echo ""
    echo "_Initial host scan is running in the background; GEMINI.md and \`${ENV_FINAL}\` will refresh automatically in a few seconds._"
    echo ""
  elif [ "$DOCKER_MODE" = proxy ] || [ "$DOCKER_MODE" = full ]; then
    if [ -z "$SCAN" ]; then
      emit_scan_missing_notice
    else
      echo ""
      echo "- **Host:** Unraid ${VERSION:-unknown} | ${HOST:-unknown} | ${RAM:-?} RAM | Array: ${ARRAY_SUMMARY} | Pools: ${POOLS:-none} | Containers: ${CONTAINER_COUNT} | VMs: ${VM_COUNT} | Network: ${NET_MODE_KIND}"
      if [ "$DOCKER_MODE" = proxy ]; then
        echo "- _Host details scanned at $(date -d "@${SCAN_AT:-0}" '+%Y-%m-%d %H:%M' 2>/dev/null || echo '?') by the guardian; run \`host-status\` for live state._"
      fi
      if [ -n "$SMART_BAD" ]; then
        echo "- **SMART warnings:** ${SMART_BAD}. Tell the user; \`host-status\` shows the counters."
      fi
      if [ -n "$SHARES" ]; then
        echo "- **Shares:** ${SHARES}"
      fi
      echo ""
    fi
  fi

  emit_available_paths
  emit_boot_section
  echo ""
  case "$NET_MODE_KIND" in
    host)    echo "**Network mode:** host (shares the Unraid host's network stack)." ;;
    bridge)  echo "**Network mode:** bridge/custom (outbound works; inbound needs published ports; see \`${ENV_FINAL}\`)." ;;
    *)       echo "**Network mode:** unknown (host scan unavailable)." ;;
  esac
} >> "$DEST"

# ── Append user's custom section and move into place under a short lock ──────
# Read ## Custom only now, inside the lock, so concurrent refreshes (background
# boot scan vs manual refresh) never race or lose user edits.
LOCK_KEY=$(printf '%s' "$DEST_FINAL" | cksum | awk '{print $1}')
LOCK_FILE="/tmp/gemini-md-${LOCK_KEY}.lock"
if command -v flock >/dev/null 2>&1; then
  exec 8>"$LOCK_FILE"
  flock -w 15 8 || true
fi

CUSTOM_SECTION=""
if [ -f "$DEST_FINAL" ] && grep -q "^$MARKER_CUSTOM" "$DEST_FINAL"; then
  CUSTOM_SECTION=$(sed -n "/^$MARKER_CUSTOM/,\$p" "$DEST_FINAL")
fi
echo "" >> "$DEST"
if [ -n "$CUSTOM_SECTION" ]; then
  echo "$CUSTOM_SECTION" >> "$DEST"
else
  cat >> "$DEST" <<'EOF'
## Custom

Add your own instructions below this line.
They will be preserved when the container restarts.

EOF
fi

if [ "$QUICK" = false ] && [ -s "$ENV_DEST" ]; then
  if [ -L "$ENV_FINAL" ]; then
    cat "$ENV_DEST" > "$ENV_FINAL"
  elif ! mv -f "$ENV_DEST" "$ENV_FINAL" 2>/dev/null; then
    cat "$ENV_DEST" > "$ENV_FINAL"
  fi
fi
if [ -s "$DEST" ]; then
  if [ -L "$DEST_FINAL" ]; then
    cat "$DEST" > "$DEST_FINAL"
  elif ! mv -f "$DEST" "$DEST_FINAL" 2>/dev/null; then
    cat "$DEST" > "$DEST_FINAL"
  fi
else
  echo "Error: generated GEMINI.md was empty (disk full?); keeping existing $DEST_FINAL untouched." >&2
  exit 1
fi
if command -v flock >/dev/null 2>&1; then
  exec 8>&-
fi

# Point Antigravity's global rules path at GEMINI.md without clobbering a
# user-authored regular file.
if [ -n "$GLOBAL_LINK" ]; then
  mkdir -p "$(dirname "$GLOBAL_LINK")" 2>/dev/null || true
  if [ -L "$GLOBAL_LINK" ] || [ ! -e "$GLOBAL_LINK" ]; then
    ln -sfn "$DEST_FINAL" "$GLOBAL_LINK"
  else
    echo "Warning: $GLOBAL_LINK exists and is not a symlink; leaving it untouched (Remote Control daemon sessions read that file instead of $DEST_FINAL)." >&2
  fi
fi

# Antigravity truncates single rule files above 24,000 bytes on line
# boundaries, which would cut off the ## Custom section at the end. Measure
# ## Custom separately so the user knows exact remaining headroom.
total_bytes=$(wc -c < "$DEST_FINAL" 2>/dev/null || echo 0)
custom_bytes=$(sed -n "/^$MARKER_CUSTOM/,\$p" "$DEST_FINAL" 2>/dev/null | wc -c || echo 0)
generated_bytes=$(( total_bytes - custom_bytes ))
max_custom=$(( 24000 - generated_bytes ))
[ "$max_custom" -lt 0 ] && max_custom=0
headroom=$(( 24000 - total_bytes ))
if [ "$total_bytes" -gt 24000 ]; then
  echo "Warning: $DEST_FINAL is $total_bytes bytes (above Antigravity's 24,000-byte per-file rule limit, which can truncate ## Custom). Generated base+summary is $generated_bytes bytes; ## Custom is $custom_bytes bytes (max ~$max_custom bytes). Move long notes into separate files under /workspace and reference them from ## Custom." >&2
fi

echo "GEMINI.md generated at $DEST_FINAL ($total_bytes / 24000 bytes; generated: $generated_bytes bytes, Custom: $custom_bytes / $max_custom bytes max, ${headroom} bytes headroom). Full environment at $ENV_FINAL."
