# Pre-Release Checklist

Run through this checklist before tagging any new release (`vX.Y.Z` or `vX.Y.Z-beta.N`):

1. **Check upstream (`mygrexit/claude-unraid-manager`) for drift:**
   - Pull or inspect recent commits on `https://github.com/mygrexit/claude-unraid-manager` since the last sync.
   - Review changes to `claude-guard`, `claude-audit`, `guardian`, `guardian-audit`, `guardian-watch`, `host`, `host-scan.sh`, `logs`, `healthcheck`, `claude-md/base.md`, and templates; decide per change to port, adapt, or skip.
2. **Verify no personal / server-specific references leaked:**
   - Confirm no hostnames, share names, custom rule paths, or private repos appear anywhere in the repo.
3. **Run static checks & unit tests locally:**
   - `shellcheck` across all shell scripts (0 warnings).
   - Validate `unraid-template.xml`, `unraid-template-guardian.xml`, `agy/settings.json` (including RE2 regex rules), and `skills/*/SKILL.md`.
   - `bash tests/run.sh` (including guard red-team, redirect, audit, and daemon tests).
4. **Update templates & docs:**
   - Update `<Changes>` in `unraid-template.xml` and `unraid-template-guardian.xml`.
   - Keep `docs/getting-started.md`, `docs/usage.md`, and `docs/security.md` aligned with shipped defaults and startup output.
5. **Tag, push, and verify CI green:**
   - Push `main` and tag `vX.Y.Z[-beta.N]`.
   - Verify all three CI jobs (`test`, `build` including smoke + `tests/proxy-acceptance.sh`, `release`) pass.
6. **Live validation (when testing on Unraid):**
   - Run `doctor` inside the updated container.
   - Optional: run `bash tests/prompt-budget.sh` on a signed-in container to verify read-only tasks require zero unexpected approvals.
