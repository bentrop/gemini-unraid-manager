---
name: unraid-host-reference
description: Reference for Unraid host persistence (/boot/config/), GUI/XML/Compose compatibility, mounting unmounted shares, the host wrapper, and Unraid notifications. Load only when these topics apply.
---

# Unraid Host & Integration Reference

## Mounting Unmounted Shares

Shares listed under **Shares** in `/workspace/ENVIRONMENT.md` (or `GEMINI.md`) that do not appear in **Available Paths** are not mounted in this container and cannot be read directly. Never guess paths inside them.

- With the raw Docker socket, `host ls /mnt/user/<share>` works for a quick look, not as a replacement for real file access. Behind the guardian proxy, `host` is unavailable.
- To grant access, give the user these exact steps:
  - **Unraid XML template:** Docker tab → `gemini-unraid-manager` → Edit → **Add another Path** → Host path `/mnt/user/<share>`, Container path `/<share>`, Access Mode **Read Only** (unless writes are required) → Apply.
  - **Compose Manager Plus:** Add `- /mnt/user/<share>:/<share>:ro` under `volumes:` in `compose.yaml` and run **Compose Up**.

## The `host` Wrapper (Full / Raw-Socket Mode Only)

For host tools not present in this container (`zpool`, `zfs`, `btrfs`, `virsh`, `mdcmd`, `plugin`, etc.), run `host <command>` (e.g. `host zpool status`, `host sh -c 'ls -la /boot/config/plugins/'`).

- `host` runs a short-lived helper container (`$HOST_HELPER_IMAGE`, pre-pulled at start) entering the host namespaces (`docker run --rm --privileged --pid=host <image> nsenter -t 1 -m -u -i -n -p -- <command>`).
- The outer `gemini-unraid-manager` container does not need `--privileged`, and `host` forces `/boot` read-only inside its mount view when `/host/boot` is read-only.
- Always invoke `host …` rather than spelling out `docker run … nsenter …` so permission rules recognize it cleanly. Behind the socket proxy, `host` exits `69` (`host-status` is available instead).

## Unraid GUI Compatibility

Any persistent resource created or modified via CLI must remain manageable in the Unraid web UI afterwards:

- **Docker containers:** Maintain an XML template under `/boot/config/plugins/dockerMan/templates-user/` so the container appears on the Docker tab, or manage Compose stacks cleanly under Compose Manager Plus directories.
- **VMs:** Keep libvirt domain XML compatible with Unraid's VM Manager.
- **Shares, Plugins, Pools:** Keep config changes aligned with Unraid's `/boot/config/` layout.

## Unraid Persistence Model

Unraid boots and runs from RAM; only `/boot` (the USB flash drive) persists across reboots:

- `/boot/config/` — persistent settings, plugins, templates, share configs, `go` script.
- `/boot/config/go` — runs on every boot after `emhttp` starts.
- `/boot/config/plugins/` — plugin packages and settings reinstalled on each boot.
- `/boot/config/pools/<name>.cfg` — pool configs (mounted at `/mnt/<name>`).
- Everything else in `/etc`, `/usr`, `/var` is rebuilt from scratch at boot.

## Unraid Notifications (Raw-Socket Mode Only)

Send alerts to the user's configured Unraid notification agents (email, Pushover, Discord, etc.) via:

```bash
host /usr/local/emhttp/webGui/scripts/notify -e "Event" -s "Subject" -d "Description" -i "normal|warning|alert"
```
