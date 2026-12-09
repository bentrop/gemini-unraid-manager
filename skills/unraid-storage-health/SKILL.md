---
name: unraid-storage-health
description: Interprets Unraid storage health across ZFS pools, btrfs pools, the Unraid parity array, and SMART disk counters, and recommends safe verification steps. Don't use for formatting disks, wiping partitions, or deleting datasets.
---

# Unraid Storage & SMART Health

Use this checklist whenever the user asks about drive health, SMART alerts, degraded pools, parity checks, or disk space on Unraid:

## Data Collection

1. Run `host-status` (or in full-access mode: `host zpool status`, `host btrfs filesystem show`, `host mdcmd status`) and read `/workspace/ENVIRONMENT.md` for baseline layout.
2. Check mount space with `host df -h` (full mode) before blaming a full cache/docker image vs a failing drive.

## Interpreting Key Signals

- **SMART (SATA/SAS):**
  - `realloc` (`Reallocated_Sector_Ct`), `pending` (`Current_Pending_Sector`), `offline_unc` (`Offline_Uncorrectable`) > 0: physical media degradation — prioritize backups and plan drive replacement.
  - `crc` (`UDMA_CRC_Error_Count`) increasing while media counters are 0: usually a loose/bad SATA cable or HBA port, not a dying disk (counter never resets to 0; watch whether it grows).
- **SMART (NVMe):**
  - `crit_warn` non-zero or `media_err` > 0: urgent hardware warning.
  - `used` (`Percentage Used`) near or above 100%: wear indicator (check remaining spare blocks before panicking).
- **ZFS:**
  - `DEGRADED` / `FAULTED` vdev or `READ`/`WRITE`/`CKSUM` > 0: check scrub status and whether errors are permanent or checksum-repaired. Never run `zpool clear` before noting the error counts.
- **Unraid Array:**
  - `DISK_DSBL` means Unraid kicked the disk out after a write failure (emulated by parity). Check SMART and cabling before rebuilding — never run `New Config` or format an emulated disk.
  - `mdResyncPos` > 0 means a parity check or rebuild is active; avoid unnecessary heavy I/O or reboots until it completes.

## Safety Boundaries

- Never propose `mkfs`, `wipefs`, `sgdisk --zap`, `zpool destroy`, or `zfs destroy` without explicit user intent (catastrophic commands are blocked by `gemini-guard` and belong in the Unraid GUI/terminal).
- Always recommend verifying backups before any pool rebuild, resilver, or scrub-triggered replacement.
