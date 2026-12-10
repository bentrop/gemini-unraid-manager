# shellcheck shell=sh
# host-scan.sh — read-only overview of the Unraid host, run on the host itself
# (nsenter into PID 1, so every command is the host's own binary: GNU grep,
# zpool, mdcmd, ...). Plain sh: it is passed to `sh -c`.
#
# One ::KEY::value line per item. Values that span several lines are joined
# with "|" so the whole value stays on its ::KEY:: line; lists use ",".
#
# Independent probes (SMART per disk, ZFS, btrfs, libvirt VMs) run concurrently
# so scans finish in a few seconds instead of waiting sequentially on each
# subsystem. Share names come from Unraid's state in RAM, not from a listing of
# /mnt/user. SCAN_ROOT prefixes the Unraid state files for tests; on the host
# it is empty.

# "a,b," from the files <dir>/*.<ext>, without the extension.
names() {
  for f in "$1"/*."$2"; do
    [ -e "$f" ] || continue
    f=${f##*/}
    printf "%s," "${f%."$2"}"
  done
}

echo "::VERSION::$(grep -oP "(?<=version=\")[^\"]+" /etc/unraid-version 2>/dev/null)"
echo "::HOSTNAME::$(hostname)"
echo "::CPU::$(grep -m1 "model name" /proc/cpuinfo 2>/dev/null | cut -d: -f2 | xargs)"
echo "::RAM::$(free -h 2>/dev/null | awk "/Mem:/{print \$2}")"
echo "::UPTIME::$(uptime -p 2>/dev/null || uptime | sed "s/.*up /up /" | sed "s/,.*load.*//")"
echo "::NETNS::$(readlink /proc/self/ns/net 2>/dev/null)"

t=$(mktemp -d 2>/dev/null || true)
to=""; command -v timeout >/dev/null 2>&1 && to="timeout 90"

# Launch independent slow probes concurrently (SMART, ZFS, btrfs, VMs).
if [ -n "$t" ]; then
  if command -v smartctl >/dev/null 2>&1; then
    disks=$(lsblk -dno NAME,TYPE 2>/dev/null | awk '$2 == "disk" {print $1}' | while read -r d; do
      [ -e "${SCAN_ROOT:-}/sys/block/$d/device" ] && echo "$d"; done)
    for d in $disks; do $to smartctl -i -H -A "/dev/$d" > "$t/smart-$d" 2>/dev/null & done
  fi

  if command -v zpool >/dev/null 2>&1; then
    {
      echo "::ZFS_POOLS::$(zpool list -Ho name,size,alloc,free,health 2>/dev/null | tr "\n" "|")"
      echo "::ZFS_DATASETS::$(zfs list -Ho name,used,avail,mountpoint 2>/dev/null | head -30 | tr "\n" "|")"
      # -t: snapshots inherit the property and would be listed too.
      echo "::ZFS_ENCRYPTED::$(zfs get -Ho name,value encryption -t filesystem,volume 2>/dev/null | grep -v "off$" | awk "{print \$1}" | tr "\n" ",")"
      # Vdevs, errors, scrub state; shown by host-status, not in GEMINI.md.
      echo "::ZFS_STATUS::$(zpool status 2>/dev/null | tr "\n" "|")"
    } > "$t/zfs" &
  fi

  if command -v btrfs >/dev/null 2>&1; then
    # Every btrfs filesystem, also unmounted ones (an unassigned disk); this
    # reads every block device. Loop-backed images (docker.img, libvirt.img)
    # are filtered out later.
    { echo "::BTRFS::$(btrfs filesystem show 2>/dev/null | tr "\n" "|")"; } > "$t/btrfs" &
  fi

  if command -v virsh >/dev/null 2>&1; then
    # name:state per VM (names may contain spaces, states never contain ":").
    { echo "::VMS::$(virsh list --all --name 2>/dev/null | grep -v "^$" | while IFS= read -r vm; do echo "$vm:$(virsh domstate "$vm" 2>/dev/null)"; done | tr "\n" "|")"; } > "$t/vms" &
  fi
fi

# Fast in-memory / flash metadata while background probes run.
md=$(mdcmd status 2>/dev/null || true)
echo "::ARRAY_STATE::$(printf '%s\n' "$md" | grep -E "^mdState=|^mdNumDisks=" | tr "\n" "|")"
echo "::ARRAY_DETAIL::$(printf '%s\n' "$md" | grep -E "^(mdResync|mdResyncPos|mdResyncSize|mdResyncAction|rdevName\.[0-9]+|rdevStatus\.[0-9]+|rdevNumErrors\.[0-9]+)=" | grep -v "=$" | tr "\n" "|")"
shares=$(sed -n 's/^\["\{0,1\}\([^]"]*\)"\{0,1\}\]$/\1/p' "${SCAN_ROOT:-}/var/local/emhttp/shares.ini" 2>/dev/null)
[ -n "$shares" ] || shares=$(names "${SCAN_ROOT:-}/boot/config/shares" cfg | tr "," "\n")
echo "::SHARES::$(printf "%s\n" "$shares" | sed "/^$/d" | tr "\n" ",")"
echo "::POOLS::$(names /boot/config/pools cfg)"
echo "::PLUGINS::$(names /boot/config/plugins plg)"
echo "::USERSCRIPTS::$(for d in /boot/config/plugins/user.scripts/scripts/*/; do [ -d "$d" ] || continue; f=$(basename "$d"); n=$(head -c 80 "$d/name" 2>/dev/null | tr -d "\n|:"); printf "%s:%s:%s\n" "$f" "${n:-$f}" "$(head -c 120 "$d/description" 2>/dev/null | tr "\n|" "  ")"; done | tr "\n" "|")"
echo "::DF::$(df -hT -x tmpfs -x devtmpfs -x squashfs -x overlay 2>/dev/null | awk 'NR > 1 && ($7 == "/boot" || $7 ~ /^\/mnt\/[^/]+$/) { printf "%s %s %s/%s (%s) %s\n", $7, $2, $4, $3, $6, $5 }' | tr "\n" "|")"
echo "::NETWORK::$(ip -br addr show 2>/dev/null | grep -v "^lo " | awk "{print \$1,\$2,\$3}" | tr "\n" ",")"

if [ -n "$t" ]; then
  wait
  if command -v smartctl >/dev/null 2>&1; then
    smart=""
    for d in ${disks:-}; do
      smart="$smart$(awk -v d="$d" '
        BEGIN { health = "" }
        /^(Device Model|Model Number|Product):/ { m = $0; sub(/^[^:]*:[ \t]*/, "", m); model = m }
        /overall-health self-assessment test result:/ || /^SMART Health Status:/ { h = $0; sub(/^[^:]*:[ \t]*/, "", h); gsub(/[:|]/, " ", h); health = h }
        $1 ~ /^[0-9]+$/ && NF >= 10 { raw[$2] = $10 }
        /^Critical Warning:/ { kv = kv " crit_warn=" $NF }
        /^Percentage Used:/ { kv = kv " used=" $NF }
        /^Media and Data Integrity Errors:/ { v = $NF; gsub(/,/, "", v); kv = kv " media_err=" v }
        /^Temperature:/ { kv = kv " temp=" $2 }
        /^Power On Hours:/ { v = $NF; gsub(/,/, "", v); kv = kv " hours=" v }
        END {
          split("Reallocated_Sector_Ct=realloc Current_Pending_Sector=pending Offline_Uncorrectable=offline_unc UDMA_CRC_Error_Count=crc Temperature_Celsius=temp Power_On_Hours=hours", map, " ")
          for (i = 1; i in map; i++) { split(map[i], p, "="); if (p[1] in raw) kv = kv " " p[2] "=" raw[p[1]] }
          if (model == "" && health == "" && kv == "") { printf "%s:unavailable", d; exit }
          gsub(/[:|]/, " ", model)
          printf "%s:%s:%s:%s", d, model, (health == "" ? "unknown" : health), substr(kv, 2)
        }' "$t/smart-$d")|"
    done
    echo "::SMART::$smart"
  fi
  [ -r "$t/zfs" ]   && cat "$t/zfs"
  [ -r "$t/btrfs" ] && cat "$t/btrfs"
  [ -r "$t/vms" ]   && cat "$t/vms"
  rm -rf "$t"
fi
