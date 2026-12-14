# shellcheck shell=bash
# ── Scanner: full scan, host networking ──────────────────────────────────────
echo "scanner: full scan in host network mode"
rm -f "$TMP/GEMINI.md" "$TMP/ENVIRONMENT.md"
write_scan "$OWN_NETNS"
run_generator
base_md_bytes=$(wc -c < "$ROOT/gemini-md/base.md")
if [ "$base_md_bytes" -lt 6500 ]; then pass "gemini-md/base.md is slim ($base_md_bytes bytes < 6500)"; else fail "gemini-md/base.md too large: $base_md_bytes bytes"; fi
gemini_md_bytes=$(wc -c < "$TMP/GEMINI.md")
if [ "$gemini_md_bytes" -lt 10000 ]; then pass "GEMINI.md is compact ($gemini_md_bytes bytes < 10000)"; else fail "GEMINI.md too large: $gemini_md_bytes bytes"; fi
expect_contains "$TMP/GEMINI.md" "Unraid 7.0.1"
expect_contains "$TMP/GEMINI.md" "ENVIRONMENT.md"
expect_contains "$TMP/GEMINI.md" "**Shares:** appdata, media"
expect_contains "$TMP/GEMINI.md" "### Asking for permission"
expect_contains "$TMP/GEMINI.md" "If shell commands fail to execute at all"
expect_contains "$TMP/GEMINI.md" "### Boot Configuration (read-only)"
expect_not_contains "$TMP/GEMINI.md" "Boot Configuration (not mounted)"
expect_contains "$TMP/GEMINI.md" "**Network mode:** host"
expect_contains "$TMP/GEMINI.md" "## Custom"
expect_not_contains "$TMP/GEMINI.md" "## Language"
expect_contains "$TMP/ENVIRONMENT.md" "Unraid 7.0.1"
expect_contains "$TMP/ENVIRONMENT.md" "tank 10.9T 4.2T 6.7T ONLINE"
expect_contains "$TMP/ENVIRONMENT.md" "nvme 1.8T 900G 900G ONLINE"
expect_contains "$TMP/ENVIRONMENT.md" "nvme/appdata 50G 900G /mnt/nvme/appdata"
expect_contains "$TMP/ENVIRONMENT.md" "Encrypted datasets: nvme/secrets"
expect_contains "$TMP/ENVIRONMENT.md" "**Unraid array:** STARTED (mdNumDisks=5)"
expect_contains "$TMP/ENVIRONMENT.md" "cache, nvme"
expect_contains "$TMP/ENVIRONMENT.md" "**Shares:** appdata, media"
GEMINI_LANG=German run_generator
expect_contains "$TMP/GEMINI.md" "Respond in German, and write your permission explanations in it too."
run_generator
expect_contains "$TMP/ENVIRONMENT.md" "- win11 (shut off)"
expect_contains "$TMP/ENVIRONMENT.md" "- Home Assistant (running)"
expect_contains "$TMP/ENVIRONMENT.md" "Label: 'cache2'  uuid: 1111-2222"
expect_contains "$TMP/ENVIRONMENT.md" "Total devices 2 FS bytes used 100.00GiB"
expect_not_contains "$TMP/ENVIRONMENT.md" "79cc1003-f05f-4e01-babc-1e6ebe37e682"
expect_not_contains "$TMP/ENVIRONMENT.md" "/dev/sdc1"
expect_contains "$TMP/ENVIRONMENT.md" "- unassigned.devices"
expect_contains "$TMP/ENVIRONMENT.md" "- ZFS Snapshot — Daily snapshots of tank/media [custom 0 3 * * *]"
expect_contains "$TMP/ENVIRONMENT.md" "- cleanup-tmp [disabled]"
# User Scripts shows descriptions as HTML: tags go, entities are decoded, and
# only "custom" shows the cron line (other frequencies keep a stale one).
expect_contains "$TMP/ENVIRONMENT.md" "- plex codec — Fix codecs (see https://example.org/a)! Tom & Jerry [daily]"
expect_not_contains "$TMP/ENVIRONMENT.md" "<br>"
expect_not_contains "$TMP/ENVIRONMENT.md" "[daily 0 4"
expect_contains "$TMP/ENVIRONMENT.md" "- cut desc — Long text"
expect_not_contains "$TMP/ENVIRONMENT.md" "<a href"
expect_contains "$TMP/ENVIRONMENT.md" "- empty custom [custom]"
expect_contains "$TMP/ENVIRONMENT.md" "- lt text — Warn if size < 5GB <x> \"q\" it's it's end"
expect_not_contains "$TMP/ENVIRONMENT.md" "[disabled 0 4"
expect_contains "$TMP/ENVIRONMENT.md" "- Lock Dataset"
expect_not_contains "$TMP/ENVIRONMENT.md" "- Lock Dataset —"
expect_contains "$TMP/ENVIRONMENT.md" "- plex (plexinc/pms-docker, Up 3 days)"
expect_contains "$TMP/ENVIRONMENT.md" "### Containers (2 total)"
expect_not_contains "$TMP/ENVIRONMENT.md" "list truncated"
if [ -e /proc/self/ns/net ]; then
  expect_contains "$TMP/ENVIRONMENT.md" "Running in **host** network mode"
fi
expect_not_contains "$TMP/ENVIRONMENT.md" "0 data disks"
expect_contains "$TMP/ENVIRONMENT.md" "- eth0 UP 192.168.1.10/24"
expect_contains "$TMP/ENVIRONMENT.md" "- bond0 UP"
expect_contains "$TMP/ENVIRONMENT.md" "- br0 UP 192.168.1.10/24"
expect_contains "$TMP/ENVIRONMENT.md" "- tailscale1 UNKNOWN 100.110.244.19/32"
for junk in veth1a2b3c vnet0 shim-br0 tunl0 docker0 br-79c60d7ee5a9 virbr0; do
  expect_not_contains "$TMP/ENVIRONMENT.md" "$junk"
done
expect_not_contains "$TMP/GEMINI.md" "| \`/media\` |"
expect_contains "$TMP/GEMINI.md" "| \`/host/boot\` | read-only |"
expect_contains "$TMP/GEMINI.md" "| \`/photos\` | read-write |"
expect_contains "$TMP/GEMINI.md" "| \`/My Photos\` | read-write |"          # \040 decoded
expect_not_contains "$TMP/GEMINI.md" '\040'
expect_contains "$TMP/GEMINI.md" "| \`/archive\` | read-only |"            # ro superblock, rw bind
expect_contains "$TMP/GEMINI.md" "| \`/media2\` | read-write |"            # over-mount: last wins
expect_not_contains "$TMP/GEMINI.md" "| \`/media2\` | read-only |"
expect_contains "$TMP/GEMINI.md" "| \`/mnt\` | read-write |"               # submounts folded in
expect_not_contains "$TMP/GEMINI.md" "| \`/mnt/disk1\` |"
expect_not_contains "$TMP/GEMINI.md" "| \`/mnt/cache\` |"
expect_contains "$TMP/GEMINI.md" "| \`/run/scans\` | read-write |"         # /run is not a system prefix
for sys in /root /workspace /etc/hosts /proc /var/run/docker.sock; do
  expect_not_contains "$TMP/GEMINI.md" "| \`$sys\` |"
done
expect_contains "$TMP/GEMINI.md" "Add another Path"
expect_contains "$TMP/GEMINI.md" "Shares that appear under **Shares** above"
expect_contains "$TMP/GEMINI.md" "### Boot Configuration (read-only)"
expect_not_contains "$TMP/GEMINI.md" "Boot Configuration (not mounted)"

# ── Scanner: bridge networking, custom section preserved ─────────────────────
echo "scanner: bridge network mode, custom section kept"
printf '## Custom\n\nkeep-me-across-restarts\n' > "$TMP/GEMINI.md"
write_scan "net:[1]"
run_generator
expect_contains "$TMP/GEMINI.md" "**Network mode:** bridge/custom"
expect_contains "$TMP/ENVIRONMENT.md" "Running in **bridge** (or custom) network mode"
expect_contains "$TMP/GEMINI.md" "keep-me-across-restarts"
if [ "$(grep -c '^## Custom' "$TMP/GEMINI.md")" = 1 ]; then
  pass "single Custom section"
else
  fail "duplicate Custom section"
fi

# ── Scanner: pool-only setup (Unraid 7 without an array) ─────────────────────
echo "scanner: pool-only setup"
rm -f "$TMP/GEMINI.md" "$TMP/ENVIRONMENT.md"
write_scan "net:[1]"
sed -i 's/^::ARRAY_STATE::.*/::ARRAY_STATE::mdNumDisks=0|mdState=STARTED|/' "$TMP/scan.txt"
run_generator
expect_contains "$TMP/GEMINI.md" "Array: STARTED (pool-only, 0 data disks)"
expect_contains "$TMP/ENVIRONMENT.md" "**Unraid array:** STARTED with 0 data disks"

# ── Scanner: host scan fails ─────────────────────────────────────────────────
echo "scanner: host scan failure"
rm -f "$TMP/GEMINI.md" "$TMP/ENVIRONMENT.md"
FAKE_SCAN_FAIL=1 run_generator
expect_contains "$TMP/GEMINI.md" "Host scan failed"
expect_contains "$TMP/ENVIRONMENT.md" "- plex (plexinc/pms-docker, Up 3 days)"
expect_contains "$TMP/ENVIRONMENT.md" "Network mode unknown"
expect_not_contains "$TMP/ENVIRONMENT.md" "0 data disks"
expect_not_contains "$TMP/ENVIRONMENT.md" "Unraid unknown"

# ── Scanner: no Docker socket at all ─────────────────────────────────────────
echo "scanner: no docker socket"
rm -f "$TMP/GEMINI.md" "$TMP/ENVIRONMENT.md"
DOCKER_SOCK_OVERRIDE="$TMP/does-not-exist" run_generator
expect_contains "$TMP/GEMINI.md" "No Docker access"
expect_contains "$TMP/GEMINI.md" "Host shares that are not in this table"
expect_not_contains "$TMP/GEMINI.md" "under **Shares** above"
expect_not_contains "$TMP/GEMINI.md" "and the Docker socket"
expect_contains "$TMP/GEMINI.md" "| \`/photos\` | read-write |"
expect_contains "$TMP/GEMINI.md" "## Custom"
expect_not_contains "$TMP/GEMINI.md" "rewritten as soon as it is reachable"
if [ -z "$(find "$TMP" -maxdepth 1 \( -name 'GEMINI.md.tmp.*' -o -name 'ENVIRONMENT.md.tmp.*' \))" ]; then pass "written in place atomically, no temp file left"; else fail "temp file left"; fi
mv "$TMP/GEMINI.md" "$TMP/real-gemini.md"; ln -s "$TMP/real-gemini.md" "$TMP/GEMINI.md"
DOCKER_SOCK_OVERRIDE="$TMP/does-not-exist" run_generator
if [ -L "$TMP/GEMINI.md" ] && grep -q "No Docker access" "$TMP/real-gemini.md"; then pass "symlinked GEMINI.md written through"; else fail "symlinked GEMINI.md replaced"; fi
rm -f "$TMP/GEMINI.md"; mv "$TMP/real-gemini.md" "$TMP/GEMINI.md"
DOCKER_SOCK_OVERRIDE="$TMP/does-not-exist" DOCKER_HOST="unix://$TMP/no-guardian/docker.sock" GUARDIAN_DIR="$TMP/no-guardian" HOST_SCAN_START_WAIT=1 run_generator
expect_contains "$TMP/GEMINI.md" "No Docker access"
expect_contains "$TMP/GEMINI.md" "rewritten as soon as it is reachable"

# ── Scanner: behind the guardian ─────────────────────────────────────────────
echo "scanner: behind the guardian"
rm -f "$TMP/GEMINI.md" "$TMP/ENVIRONMENT.md"
write_scan "net:[1]"
behind_guardian() { DOCKER_SOCK_OVERRIDE="$TMP/does-not-exist" DOCKER_HOST="unix://$TMP/proxy.sock" HOST_SCAN_START_WAIT=1 run_generator; }
GUARDIAN_DIR="$TMP/no-guardian" behind_guardian
expect_contains "$TMP/GEMINI.md" "Docker Access (through the socket proxy)"
expect_contains "$TMP/ENVIRONMENT.md" "- plex (plexinc/pms-docker, Up 3 days)"
expect_contains "$TMP/ENVIRONMENT.md" "### Containers (2 total)"
expect_not_contains "$TMP/GEMINI.md" "Host scan failed"
expect_contains "$TMP/GEMINI.md" "No host scan: the guardian did not answer"
expect_not_contains "$TMP/GEMINI.md" "Unraid 7.0.1"
expect_not_contains "$TMP/GEMINI.md" "Docker socket is mounted"
expect_not_contains "$TMP/GEMINI.md" "No Docker access"
expect_contains "$TMP/GEMINI.md" "## Custom"
expect_not_contains "$TMP/ENVIRONMENT.md" "docker inspect <name>"

echo "scanner: behind the guardian, with its scan"
rm -f "$TMP/GEMINI.md" "$TMP/ENVIRONMENT.md"
GS="$TMP/gen-guardian"; GC="$TMP/gen-guardian-cache"; mkdir -p "$GC"
{ echo "::SCAN_AT::$(date -d '2026-12-01 10:20' +%s)"; cat "$TMP/scan.txt"; } > "$GC/scan.txt"
start_scan_server "$GS" HOST_SCAN_CACHE="$GC" HOST_SCAN_SCRIPT="$TMP/gen-scan-script" HOST_SCAN_ENTER=env
GUARDIAN_DIR="$GS" behind_guardian
expect_contains "$TMP/GEMINI.md" "Unraid 7.0.1"
expect_contains "$TMP/ENVIRONMENT.md" "tank 10.9T 4.2T 6.7T ONLINE"
expect_contains "$TMP/ENVIRONMENT.md" "### Virtual Machines"
expect_contains "$TMP/ENVIRONMENT.md" "scanned at $(date '+%Y-%m-%d') "
expect_contains "$TMP/ENVIRONMENT.md" "by the guardian"
expect_not_contains "$TMP/ENVIRONMENT.md" "scanned at 2026-12-01 10:20"
expect_contains "$TMP/ENVIRONMENT.md" "run \`host-status\`"
expect_not_contains "$TMP/ENVIRONMENT.md" "Commands: \`host "
expect_not_contains "$TMP/GEMINI.md" "No host scan"
expect_contains "$TMP/ENVIRONMENT.md" "Running in **bridge**"
expect_contains "$TMP/ENVIRONMENT.md" "the proxy refuses \`docker network ls\`"
printf '%s\n' "990 30 0:90 / /run/guardian ro,relatime - tmpfs tmpfs ro" >> "$TMP/mountinfo"
GUARDIAN_DIR=/run/guardian behind_guardian
expect_not_contains "$TMP/GEMINI.md" "| \`/run/guardian\` |"
sed -i '$d' "$TMP/mountinfo"
{ echo "::SCAN_AT::$(date +%s)"; cat "$TMP/scan.txt"; head -c 300000 /dev/zero | tr '\0' 'x'; echo; } > "$GC/scan.txt"
GUARDIAN_DIR="$GS" behind_guardian
expect_contains "$TMP/GEMINI.md" "Unraid 7.0.1"
rm -f "$GC/scan.txt"
GUARDIAN_DIR="$GS" behind_guardian
expect_contains "$TMP/GEMINI.md" "Unraid 7.0.1"
if grep -q '^::HOSTNAME::tower' "$GC/scan.txt" 2>/dev/null; then pass "no scan yet: the guardian scanned"; else fail "no scan yet: nothing scanned"; fi
rm -f "$GC/scan.txt"
start_scan_server "$GS" HOST_SCAN_CACHE="$GC" HOST_SCAN_SCRIPT="$TMP/gen-scan-script" HOST_SCAN_ENTER=false
GUARDIAN_DIR="$GS" behind_guardian
expect_contains "$TMP/GEMINI.md" "No host scan"
expect_not_contains "$TMP/GEMINI.md" "SCAN_ERROR"
stop_scan_server

# ── Scanner: unreadable mountinfo must not truncate the file ─────────────────
echo "scanner: unreadable mountinfo"
rm -f "$TMP/GEMINI.md" "$TMP/ENVIRONMENT.md"
MOUNTINFO="$TMP/no-such-mountinfo" PATH="$TMP/bin:$PATH" DOCKER_SOCK="$TMP/docker.sock" \
  GEMINI_MD_SHARE="$TMP/share" GEMINI_MD_DEST="$TMP/GEMINI.md" FAKE_SCAN="$TMP/scan.txt" \
  USERSCRIPTS_SCHEDULE="$TMP/schedule.json" bash "$ROOT/generate-gemini-md.sh" >/dev/null
expect_contains "$TMP/GEMINI.md" "Nothing from the host is mounted"
expect_contains "$TMP/GEMINI.md" "Boot Configuration (not mounted)"
expect_contains "$TMP/ENVIRONMENT.md" "### Network Mode"
expect_contains "$TMP/GEMINI.md" "## Custom"

# ── host-scan.sh itself ──────────────────────────────────────────────────────
echo "host-scan.sh"
SR="$TMP/scanroot"; mkdir -p "$SR/var/local/emhttp" "$SR/boot/config/shares" "$TMP/scanbin"
printf '#!/bin/sh\necho "$*" >> "%s/btrfs-calls"\necho "Label: none  uuid: 1"\n' "$TMP" > "$TMP/scanbin/btrfs"
chmod +x "$TMP/scanbin/btrfs"
printf '["appdata"]\nname="appdata"\n["my media"]\nname="my media"\n' > "$SR/var/local/emhttp/shares.ini"
: > "$SR/boot/config/shares/from-flash.cfg"
scan() { SCAN_ROOT="$SR" PATH="$TMP/scanbin:$PATH" sh "$ROOT/host-scan.sh" 2>/dev/null; }
out=$(scan)
case "$out" in *"::SHARES::appdata,my media,"*) pass "shares from emhttp state" ;; *) fail "shares: $(printf '%s' "$out" | grep SHARES)" ;; esac
if [ "$(cat "$TMP/btrfs-calls")" = "filesystem show" ]; then pass "btrfs: every filesystem, mounted or not"; else fail "btrfs called as: $(cat "$TMP/btrfs-calls")"; fi
rm "$SR/var/local/emhttp/shares.ini"
case "$(scan)" in *"::SHARES::from-flash,"*) pass "shares from the flash configs as fallback" ;; *) fail "shares fallback" ;; esac
printf '#!/bin/sh\nprintf "sda disk\\nsdb disk\\nsdc disk\\nsdd disk\\nnvme0n1 disk\\nzd16 disk\\nloop0 loop\\nsr0 rom\\n"\n' > "$TMP/scanbin/lsblk"
for d in sda sdb sdc sdd nvme0n1; do mkdir -p "$SR/sys/block/$d/device"; done
cat > "$TMP/scanbin/smartctl" <<EOF
#!/bin/sh
echo "\$*" >> "$TMP/smartctl-calls"
case "\$*" in
  *sda) echo "/dev/sda: Unknown USB bridge"; exit 1 ;;
  *sdb) cat <<'OUT'
Device Model:     WDC WD80EFAX-68KNBN0
SMART overall-health self-assessment test result: PASSED
ID# ATTRIBUTE_NAME          FLAG     VALUE WORST THRESH TYPE      UPDATED  WHEN_FAILED RAW_VALUE
  5 Reallocated_Sector_Ct   0x0033   100   100   005    Pre-fail  Always       -       0
  9 Power_On_Hours          0x0032   095   095   000    Old_age   Always       -       38211
194 Temperature_Celsius     0x0002   171   171   000    Old_age   Always       -       35 (Min/Max 20/45)
197 Current_Pending_Sector  0x0022   100   100   000    Old_age   Always       -       8
199 UDMA_CRC_Error_Count    0x000a   200   200   000    Old_age   Always       -       0
OUT
  ;;
  *sdc) sleep 1; printf 'Device Model:     ST4000\nSMART overall-health self-assessment test result: PASSED\n' ;;
  *sdd) printf 'Product:              ST4000NM\nSMART Health Status: HARDWARE IMPENDING FAILURE GENERAL HARD DRIVE FAILURE [asc=5d, ascq=10]\n' ;;
  *nvme0n1) cat <<'OUT'
Model Number:                       Samsung SSD 980 PRO 2TB
SMART overall-health self-assessment test result: FAILED!
Critical Warning:                   0x04
Temperature:                        41 Celsius
Percentage Used:                    3%
Power On Hours:                     12,345
Media and Data Integrity Errors:    0
OUT
  ;;
esac
EOF
chmod +x "$TMP/scanbin/smartctl" "$TMP/scanbin/lsblk"
smart=$(scan | sed -n 's/^::SMART:://p')
case "$smart" in *"sdb:WDC WD80EFAX-68KNBN0:PASSED:realloc=0 pending=8 crc=0 temp=35 hours=38211|"*) pass "SMART: ATA counters" ;; *) fail "SMART ATA: $smart" ;; esac
case "$smart" in *"nvme0n1:Samsung SSD 980 PRO 2TB:FAILED!:crit_warn=0x04 temp=41 hours=12345 used=3% media_err=0|"*|*"nvme0n1:Samsung SSD 980 PRO 2TB:FAILED!:crit_warn=0x04 temp=41 used=3% hours=12345 media_err=0|"*) pass "SMART: NVMe counters" ;; *) fail "SMART NVMe: $smart" ;; esac
case "$smart" in *"sdc:ST4000:PASSED:|"*) pass "SMART: a slow (spinning up) disk is read too" ;; *) fail "SMART slow disk: $smart" ;; esac
case "$smart" in *"sda:unavailable|"*) pass "SMART: device without SMART marked" ;; *) fail "SMART unavailable: $smart" ;; esac
case "$smart" in *loop0*|*sr0*) fail "SMART: loop/optical listed" ;; *) pass "SMART: disks only" ;; esac
if [ "$(grep -c . "$TMP/smartctl-calls")" = 5 ]; then pass "smartctl once per physical disk"; else fail "smartctl calls: $(cat "$TMP/smartctl-calls")"; fi
case "$smart" in *zd16*) fail "SMART: zvol listed" ;; *) pass "SMART: no zvols" ;; esac
case "$smart" in *"sdd:ST4000NM:HARDWARE IMPENDING FAILURE GENERAL HARD DRIVE FAILURE [asc=5d, ascq=10]:|"*) pass "SMART: SAS health status in full" ;; *) fail "SMART SAS: $smart" ;; esac
printf '::SCAN_AT::%s\n::HOSTNAME::tower\n::SMART::%s\n' "$(date +%s)" "$smart" > "$TMP/smart-scan"
mkdir -p "$TMP/smartbin"
printf '#!/bin/sh\ncat "%s"\n' "$TMP/smart-scan" > "$TMP/smartbin/host"; chmod +x "$TMP/smartbin/host"
out=$(env -u DOCKER_HOST DOCKER_SOCK="$TMP/docker.sock" GEMINI_MD_SHARE="$TMP/share" PATH="$TMP/smartbin:$PATH" bash "$ROOT/host-status" 2>&1)
case "$out" in *"sda: unavailable"*"sdb: WDC WD80EFAX-68KNBN0, PASSED, realloc=0 pending=8"*) pass "host-status: SMART per disk" ;; *) fail "host-status SMART: $out" ;; esac
write_scan "net:[1]"
echo "::SMART::sdb:WDC WD80:PASSED:realloc=0|nvme0n1:Samsung 980:FAILED!:crit_warn=0x04|sda:unavailable|sde:Foo:unknown:|" >> "$TMP/scan.txt"
rm -f "$TMP/GEMINI.md"; run_generator
expect_contains "$TMP/GEMINI.md" "**SMART warnings:** nvme0n1 (Samsung 980: FAILED!)"
expect_not_contains "$TMP/GEMINI.md" "sde (Foo"
expect_not_contains "$TMP/GEMINI.md" "sdb (WDC"
write_scan "net:[1]"
if grep -v '^ *#' "$ROOT/host-scan.sh" | grep -q '/mnt/user'; then
  fail "host-scan.sh touches /mnt/user"
else
  pass "host-scan.sh does not touch /mnt/user"
fi

