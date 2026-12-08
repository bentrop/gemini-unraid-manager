# Hardening ideas (backlog)

Ideas to shrink the blast radius of the Docker socket without losing the point of the tool. Not implemented yet.

## 1. Unraid API with a scoped key as the default tier

Unraid 7.2+ ships a GraphQL API (`https://<host>:<port>/graphql`, header `x-api-key`) whose keys carry permissions per resource (`DOCKER`, `VMS`, `ARRAY`, `DISK`, `SHARE`, `LOGS`, ...) and action (`READ_ANY`, `UPDATE_ANY`, `DELETE_ANY`, ...).

| Tier | Access |
|---|---|
| observe (default) | API key with `READ_ANY` on chosen resources, no Docker socket |
| operate | + `DOCKER:UPDATE_ANY`, `VMS:UPDATE_ANY` |
| full | Docker socket + `host`, as today; explicit opt-in |

## 2. Untrusted content is a prompt-injection path

With a media or download share mounted, file names, NFO files, subtitles and metadata are chosen by whoever published the release. Do not mount download/incoming folders; mount curated libraries read-only only when needed.

## 3. `/boot` read-only still exposes secrets

The flash drive holds plaintext credentials of the host (backup repository passwords, S3 keys, plugin tokens). Read-only does not prevent reading them. Consider not mounting `/boot` by default and reading only required paths on demand.

## 4. Always-on vs. on demand

An always-on container with the Docker socket is a standing root-equivalent target. Starting it only for a session and stopping it afterwards removes idle exposure.
