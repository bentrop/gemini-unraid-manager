---
name: unraid-safe-updates
description: Guides safe updates of Unraid Docker containers, Compose stacks, or plugins by checking current versions, mounts, backups, and post-update logs. Don't use for initial container creation or storage troubleshooting.
---

# Unraid Safe Update Checklist

Follow this sequence whenever the user asks to update a container, Compose stack, or Unraid plugin:

## Pre-Update Checks

1. **Identify current state:**
   - Check running image tag and uptime with `docker ps -a`.
   - Read recent logs (`logs <container> --tail 50`) so pre-existing warnings are not mistaken for new breakage.
   - Check whether the container is managed by **Compose Manager Plus** or an **Unraid XML template** (see `unraid-docker-management`).
2. **Check for breaking changes & backups:**
   - For stateful services (databases, media managers, reverse proxies, home automation), confirm the user has a recent `appdata` backup or ZFS snapshot before upgrading across major versions.
   - Warn if a container tracks `:latest` vs a pinned major tag when a breaking release is involved.

## Applying the Update

- **Behind the guardian proxy:** Pulling images and recreating containers is intentionally refused by the proxy. Give the user the exact Unraid GUI action (**Docker** → **Apply Update**, or **Compose** → **Update Stack**), and offer to verify logs and health once they run it.
- **With the raw Docker socket:** Outline the exact steps and expected downtime first, wait for confirmation, and keep the update aligned with the user's Compose file or XML template.

## Post-Update Verification

1. Confirm container status (`docker ps -a`) shows `Up` (and `healthy` if a healthcheck exists).
2. Inspect startup logs with `logs <container> --tail 80` for schema migrations, permission errors, or crash loops.
3. Remind the user how to roll back (previous image tag or snapshot) if anything looks wrong.
