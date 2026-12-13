---
name: Bug report
about: Report a bug or unexpected prompt/behavior in Gemini Unraid Manager
title: "[Bug]: "
labels: bug
---

### Summary

Describe what happened and what you expected to happen.

### Environment

- **Unraid version:** (e.g. 7.4.1)
- **Mode:** Guardian proxy (default) / Raw Docker socket
- **CLI & Remote Control:** `AGENT_CLI=agy` / `gemini` (Remote Control WebUI or Unraid Console)
- **Image tag:** `:latest` / `:beta` / specific version

### Diagnostics (`doctor`)

Paste the output of:

```bash
docker exec gemini-unraid-manager doctor --plain
```

<details>
<summary>doctor output (review before posting: make sure no personal OAuth codes, API keys, or private host details appear)</summary>

```text
Paste output here
```

</details>

### Container logs

Include the relevant startup/error lines from **Unraid Docker tab → Logs** (for both `gemini-unraid-manager` and `gemini-unraid-manager-guardian` if running in Guardian mode).

> **Privacy check:** Before submitting, scan logs and screenshots to make sure no personal API keys, OAuth codes, or private host details are included (`doctor` does not print secrets, and audit logs redact them best-effort, but always review logs before sharing).
