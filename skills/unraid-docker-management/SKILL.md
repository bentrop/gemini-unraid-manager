---
name: unraid-docker-management
description: Manages Docker containers and Compose stacks on Unraid while keeping them compatible with the Unraid Docker tab, XML templates, and Compose Manager Plus. Don't use for read-only log triage (use unraid-diagnostics).
---

# Unraid Docker & Compose Management

Changes made from the CLI must remain cleanly manageable in the Unraid GUI afterwards.

## Rules of Thumb

1. **Check how a container is managed before changing it:**
   - **Compose Manager Plus:** Managed via a `docker-compose.yml` / `compose.yaml` stack (typically under `/boot/config/plugins/compose.manager/projects/<stack>/`). Edit the Compose file and recreate via Compose — do not silently recreate a Compose container with ad-hoc `docker run`.
   - **Unraid XML templates:** Managed via `/boot/config/plugins/dockerMan/templates-user/my-<name>.xml`. Any persistent env var, port, or volume change must be reflected in the template or Unraid will revert it on the next GUI update.
2. **Respect the active Docker boundary:**
   - Behind the **guardian proxy**: only container `start`, `stop`, `restart`, `ps`, `stats`, `top`, `images`, and `logs` are available. Give the user exact Unraid GUI or Compose Manager steps for edits, pulls, or recreates.
   - With the **raw Docker socket**: inspect existing config (`docker inspect <name>`) before proposing changes, and explain downtime/consequences in 1–2 plain sentences before any mutating command.
3. **Unraid-specific path pitfalls:**
   - Never create mounts pointing at nonexistent `/mnt/user/<typo>` paths — Unraid's FUSE layer will auto-create an unintended top-level share.
   - Keep `appdata` paths consistent with the user's pool/share layout (exclusive cache-only pools avoid FUSE overhead for SQLite/small-write workloads).
   - Mount optional data shares `:ro` unless the container genuinely needs write access.
4. **Always verify after a change:** Run `docker ps -a` and `logs <container> --tail 50` to confirm clean startup and no crash loop.
