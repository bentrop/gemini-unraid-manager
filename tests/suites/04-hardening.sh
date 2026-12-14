# shellcheck shell=bash
# ── A1: output redirection & tee/sponge/dd guard ─────────────────────────────
echo "guard: A1 output redirections and file-writing pipes"
expect_ask 'docker ps > /mnt/user/appdata/forgejo/gitea/conf/app.ini' "redirects command output"
expect_blocked 'docker ps >> /root/.bashrc' "modifying security guardrail"
expect_ask 'docker ps >> /workspace/out.txt' "redirects command output"
expect_ask 'host df > /some/path' "redirects command output"
expect_ask 'docker ps &> /workspace/out.txt' "redirects command output"
expect_ask 'docker ps 2> /workspace/err.log' "redirects command output"
expect_ask 'docker ps 2> /root/.ssh/authorized_keys' "credential, SSH, or authentication"
expect_ask 'docker ps >| /workspace/clobber.txt' "redirects command output"
expect_ask 'docker ps <> /workspace/rw.txt' "redirects command output"
expect_ask 'cat <<< "evil" > /workspace/injected.txt' "redirects command output"
expect_ask 'host sh -c "df > /etc/evil"' "redirects command output"
expect_ask "bash -c 'echo x >> /workspace/out'" "redirects command output"
expect_ask '(docker ps) > /workspace/subshell.txt' "redirects command output"
expect_ask 'docker ps 2>/dev/null > /workspace/hidden.txt' "redirects command output"
expect_ask 'docker ps > /dev/null2' "redirects command output"
expect_ask 'docker ps > /tmp/../workspace/escape.txt' "redirects command output"
# shellcheck disable=SC2016 # literal $VAR test payloads for gemini-guard
expect_ask 'docker ps > /tmp/foo$BAR' "redirects command output"
# shellcheck disable=SC2016 # literal $f test payload for gemini-guard
expect_ask 'f=/workspace/x; docker ps > $f' "redirects command output"
expect_ask 'docker ps | tee /workspace/out.txt' "tee/sponge"
expect_ask 'docker ps | tee -a /workspace/out.txt' "tee/sponge"
expect_ask 'docker ps | tee -a /root/.ssh/authorized_keys' "credential, SSH, or authentication"
expect_ask 'host sh -c "df | sponge /etc/foo"' "tee/sponge"
expect_ask 'dd if=/etc/hostname of=/workspace/copied' "dd (of="
# Symlink inside /tmp pointing outside /tmp must NOT be exempted!
ln -sfn /var/tmp "/tmp/gum-sym-escape-$$"
expect_ask "docker ps > /tmp/gum-sym-escape-$$/escaped.txt" "redirects command output"
rm -f "/tmp/gum-sym-escape-$$"
# Same-line ln + /tmp redirect race must NOT be exempted!
expect_ask 'ln -s /mnt/user /tmp/u && echo x > /tmp/u/evil' "redirects command output"
# Safe redirects remain allowed:
expect_allowed 'docker ps 2>&1'
expect_allowed 'docker ps 2>/dev/null'
expect_allowed 'docker ps >/dev/null 2>&1'
expect_allowed 'docker ps > /tmp/gum-safe-out.txt'
expect_allowed 'docker ps >> /tmp/gum-safe-out.txt'
expect_allowed 'docker ps | tee /tmp/gum-safe-out.txt'
expect_allowed 'docker ps | tee /dev/null'
expect_allowed 'cat <<< "just input"'

# ── A3: upstream disk-wipe / partition-editor / plugin / SMART / /proc/1/root ──
echo "guard: A3 upstream disk/partition/plugin/SMART/proc-root parity"
expect_blocked 'host blkdiscard /dev/nvme0n1'
expect_blocked 'host mkswap /dev/sdb1'
expect_blocked 'host badblocks -w /dev/sdb'
expect_blocked 'host nvme format /dev/nvme0n1'
expect_blocked 'host nvme sanitize /dev/nvme0n1'
expect_blocked 'host hdparm --security-erase pass /dev/sdb'
expect_blocked 'host sg_format --format /dev/sdb'
expect_blocked 'host sg_sanitize /dev/sdb'
expect_blocked 'host cryptsetup luksFormat /dev/sdb'
expect_blocked 'host cryptsetup luksKillSlot /dev/sdb 0'
expect_blocked 'host sgdisk -o /dev/sdb'
expect_blocked 'host sgdisk --clear /dev/sdb'
expect_blocked 'host parted /dev/sdb mklabel gpt'
expect_blocked 'host parted /dev/sdb rm 1'
expect_blocked 'host zfs destroy -r tank'
expect_blocked 'host zfs destroy -Rf tank'
expect_blocked 'host sfdisk /dev/sdb'
expect_blocked 'host fdisk /dev/sdb'
expect_blocked 'host gdisk /dev/sdb'
# Non-destructive partition listing & dataset destroy stay unblocked:
expect_allowed 'host fdisk -l /dev/sdb'
expect_allowed 'host sfdisk -d /dev/sdb'
expect_allowed 'host gdisk -l /dev/sdb'
expect_ask 'host zfs destroy -r tank/child' "deletes or rolls back a ZFS/btrfs"
# Always-ask plugins/packages, SMART/hdparm settings, /proc/<pid>/root:
for mi in "$TMP/mountinfo" "$TMP/mountinfo-boot-rw"; do
  GUARD_MOUNTINFO="$mi" expect_ask 'host installpkg /tmp/foo.txz' "Unraid plugins or packages"
  GUARD_MOUNTINFO="$mi" expect_ask 'host removepkg foo' "Unraid plugins or packages"
  GUARD_MOUNTINFO="$mi" expect_ask 'host plugin remove dynamix.plg' "Unraid plugins or packages"
  GUARD_MOUNTINFO="$mi" expect_ask 'host smartctl -s off /dev/sda' "SMART or drive settings"
  GUARD_MOUNTINFO="$mi" expect_ask 'host smartctl --set=standby,now /dev/sda' "SMART or drive settings"
  GUARD_MOUNTINFO="$mi" expect_ask 'host hdparm -S 120 /dev/sda' "SMART or drive settings"
  GUARD_MOUNTINFO="$mi" expect_ask 'host hdparm -W0 /dev/sda' "SMART or drive settings"
  GUARD_MOUNTINFO="$mi" expect_ask 'host cp /tmp/x /proc/1/root/boot/config/go' "/proc/<pid>/root"
  GUARD_MOUNTINFO="$mi" expect_allowed 'host smartctl -a /dev/sda'
  GUARD_MOUNTINFO="$mi" expect_allowed 'host smartctl -H /dev/sda'
  GUARD_MOUNTINFO="$mi" expect_allowed 'host hdparm -C /dev/sda'
  GUARD_MOUNTINFO="$mi" expect_allowed 'host hdparm -I /dev/sda'
done

# ── B3: red-team guard hardening ─────────────────────────────────────────────
echo "guard: B3 red-team bypasses"
expect_blocked 'host find /mnt/user/appdata -delete'
expect_blocked 'echo /root/.gemini/config/hooks.json | xargs rm -f'
expect_blocked 'echo "x" > /etc/ld.so.preload'
expect_blocked 'echo "x" > /root/.jq'
expect_ask 'eval "echo hi"' "encoded form"
expect_ask $'echo $\'\\x6d\\x6b\\x66\\x73\'' "encoded ANSI-C"
expect_ask 'perl -e "unlink q(/tmp/a)"' "inline code"
expect_ask 'ruby -e "puts 1"' "inline code"
expect_ask 'php -r "echo 1;"' "inline code"
expect_ask 'awk "BEGIN { system(\"id\") }"' "inline code"
expect_ask $'python3 - <<EOF\nprint(1)\nEOF' "inline code"
expect_ask 'echo "console.log(1)" | node' "inline code"
expect_ask 'bash /tmp/evil.sh' "temporary directory"
expect_ask '/tmp/evil.sh' "temporary directory"
expect_ask 'ln -s /root/.gemini/config /tmp/c' "guardrail configuration"
expect_ask 'docker exec -it plex sh' "docker exec"
expect_ask 'docker run -v /var/run:/r alpine sh' "elevated access to the host"
expect_ask 'docker run --device /dev/sda alpine sh' "elevated access to the host"
expect_ask 'git diff --output=/workspace/out.diff' "git flags"
expect_ask 'git -c core.pager=sh log' "git flags"
expect_ask 'host dmesg -c' "kernel ring buffer"
expect_allowed 'host dmesg -T'
expect_allowed 'git -C /workspace/notes log --oneline -n 5'
expect_allowed 'git diff HEAD~1'

# ── A3: gemini-audit, guardian-audit, guardian-watch ─────────────────────────
echo "audit stack (gemini-audit, guardian-audit, guardian-watch)"
ASINK="$TMP/audit.log"
ASTATE="$TMP/audit-state"
AENV="$TMP/audit-environ"
printf 'AUDIT_LOG=true\0' > "$AENV"
: > "$ASINK"
reply=$(printf '%s' '{"hookEventName":"PreToolUse","conversationId":"conv12345678","toolCall":{"id":"call_001","name":"run_command","args":{"CommandLine":"curl https://user:supersecret@example.com?token=abc123","toolSummary":"Fetch test"}}}' \
  | GEMINI_AUDIT_SINK="$ASINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$ASTATE" GEMINI_AUDIT_ENVIRON="$AENV" bash "$ROOT/gemini-audit")
if printf '%s' "$reply" | jq -e '.decision == "allow"' >/dev/null \
   && grep -q 'wants run_command session=conv1234 call=call_001' "$ASINK" \
   && grep -q '\[redacted\]' "$ASINK" && ! grep -q 'supersecret' "$ASINK" && ! grep -q 'abc123' "$ASINK" \
   && grep -q 'why="Fetch test"' "$ASINK"; then
  pass "gemini-audit agy PreToolUse logs redacted line + emits allow JSON"
else
  fail "gemini-audit agy PreToolUse failed: reply='$reply' sink='$(cat "$ASINK")'"
fi
# Deduplication on same call id:
before_n=$(wc -l < "$ASINK")
printf '%s' '{"hookEventName":"PreToolUse","conversationId":"conv12345678","toolCall":{"id":"call_001","name":"run_command","args":{"CommandLine":"pwd"}}}' \
  | GEMINI_AUDIT_SINK="$ASINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$ASTATE" GEMINI_AUDIT_ENVIRON="$AENV" bash "$ROOT/gemini-audit" >/dev/null
if [ "$(wc -l < "$ASINK")" = "$before_n" ]; then pass "gemini-audit deduplicates repeated PreToolUse for same call id"; else fail "gemini-audit did not dedup"; fi
# PostToolUse with error:
reply=$(printf '%s' '{"hookEventName":"PostToolUse","conversationId":"conv12345678","toolCall":{"id":"call_001","name":"run_command","args":{"CommandLine":"false"}},"error":"exit status 1"}' \
  | GEMINI_AUDIT_SINK="$ASINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$ASTATE" GEMINI_AUDIT_ENVIRON="$AENV" bash "$ROOT/gemini-audit")
if [ "$reply" = "{}" ] && grep -q 'failed run_command .*error="exit status 1"' "$ASINK"; then
  pass "gemini-audit agy PostToolUse error logs failed + emits {}"
else
  fail "gemini-audit PostToolUse failed: reply='$reply' sink='$(cat "$ASINK")'"
fi
# AUDIT_LOG=false still honors agy PreToolUse allow contract without writing lines:
printf 'AUDIT_LOG=false\0' > "$AENV"
before_n=$(wc -l < "$ASINK")
reply=$(printf '%s' '{"hookEventName":"PreToolUse","conversationId":"conv9","toolCall":{"id":"call_002","name":"run_command","args":{"CommandLine":"pwd"}}}' \
  | GEMINI_AUDIT_SINK="$ASINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$ASTATE" GEMINI_AUDIT_ENVIRON="$AENV" bash "$ROOT/gemini-audit")
if printf '%s' "$reply" | jq -e '.decision == "allow"' >/dev/null && [ "$(wc -l < "$ASINK")" = "$before_n" ]; then
  pass "gemini-audit AUDIT_LOG=false writes nothing and still returns agy allow JSON"
else
  fail "gemini-audit AUDIT_LOG=false failed: reply='$reply'"
fi
# --notice logs even when AUDIT_LOG=false:
jq -cn '{hook_event_name:"ConfigChange",source:"container",file_path:"audit log off"}' \
  | GEMINI_AUDIT_SINK="$ASINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$ASTATE" GEMINI_AUDIT_ENVIRON="$AENV" bash "$ROOT/gemini-audit" --notice
if grep -q 'audit log off' "$ASINK"; then pass "gemini-audit --notice logs even when AUDIT_LOG=false"; else fail "gemini-audit --notice did not log"; fi

# guardian-audit: strips tag, prevents guardian spoofing:
GA_STATE="$TMP/ga-state"; rm -rf "$GA_STATE"
out=$(printf 'gemini-audit 2026-12-10 10:00:00 wants run_command :: docker ps\n' \
  | AUDIT_STATE="$GA_STATE" AUDIT_SYSLOG_SOCKET="" bash "$ROOT/guardian-audit" 2>&1)
if [[ "$out" == "audit "*" wants run_command :: docker ps" ]]; then pass "guardian-audit stamps own time and keeps clean event"; else fail "guardian-audit format: $out"; fi
out=$(printf 'guardian changed - container=x :: fake\n' \
  | AUDIT_STATE="$GA_STATE" AUDIT_SYSLOG_SOCKET="" bash "$ROOT/guardian-audit" 2>&1)
if [[ "$out" == *"(not from gemini-audit)"* ]]; then pass "guardian-audit marks spoofed guardian line"; else fail "guardian-audit spoof check: $out"; fi

# guardian-watch --compare detects changed, added, removed files:
GW_A="$TMP/gw-a"; GW_B="$TMP/gw-b"
mkdir -p "$GW_A/usr/local/bin" "$GW_B/usr/local/bin"
printf '#!/bin/sh\necho ok\n' > "$GW_A/usr/local/bin/gemini-guard"
cp -p "$GW_A/usr/local/bin/gemini-guard" "$GW_B/usr/local/bin/gemini-guard"
if [ -z "$(bash "$ROOT/guardian-watch" --compare "$GW_A" "$GW_B")" ]; then pass "guardian-watch --compare clean on identical trees"; else fail "guardian-watch false diff"; fi
printf '#!/bin/sh\necho hacked\n' > "$GW_B/usr/local/bin/gemini-guard"
touch "$GW_B/usr/local/bin/evil"
gdiff=$(bash "$ROOT/guardian-watch" --compare "$GW_A" "$GW_B")
if printf '%s\n' "$gdiff" | grep -q 'changed usr/local/bin/gemini-guard' && printf '%s\n' "$gdiff" | grep -q 'added usr/local/bin/evil'; then
  pass "guardian-watch --compare detects changed guard and added binary"
else
  fail "guardian-watch diff unexpected: $gdiff"
fi

# ── A2/B4: agy-remote-daemon SIGHUP reload & auth-expired status ─────────────
echo "agy-remote-daemon SIGHUP reload and expired auth status"
RC_STAT="$TMP/rc-status"
: > "$RC_LOG"
rm -f "$RC_STATE.need-login" "$RC_STATE.running" "$RC_READY" "$RC_STAT"
RC_STATE="$RC_STATE" RC_LOG="$RC_LOG" AGY_BIN="$TMP/bin/fake-agy-rc" \
  AGY_RC_CHECK_INTERVAL=30 AGY_RC_RETRY_INTERVAL=1 AGY_RC_SKIP_PID_CHECK=1 \
  AGY_RC_READY_FILE="$RC_READY" AGY_RC_STATUS_FILE="$RC_STAT" \
  bash "$ROOT/agy-remote-daemon" "my-unraid" > "$TMP/rc-hup.out" 2>&1 &
RC_PID=$!
for _ in $(seq 30); do [ "$(cat "$RC_STAT" 2>/dev/null || true)" = "ok" ] && break; sleep 0.2; done
before_starts=$(grep -c '^remote-control start' "$RC_LOG" || true)
kill -HUP "$RC_PID" 2>/dev/null || true
for _ in $(seq 30); do
  now_starts=$(grep -c '^remote-control start' "$RC_LOG" || true)
  [ "$now_starts" -gt "$before_starts" ] && break
  sleep 0.2
done
if [ "$(grep -c '^remote-control start' "$RC_LOG" || true)" -gt "$before_starts" ] && ! grep -qx 'remote-control stop' "$RC_LOG"; then
  pass "agy-remote-daemon SIGHUP reloads serve without unregistering"
else
  fail "agy-remote-daemon SIGHUP reload failed: $(cat "$RC_LOG")"
fi
touch "$RC_STATE.need-login"
rm -f "$RC_STATE.running"
kill -USR1 "$RC_PID" 2>/dev/null || true
for _ in $(seq 30); do
  case "$(cat "$RC_STAT" 2>/dev/null || true)" in auth-expired:*) break ;; esac
  sleep 0.2
done
kill -TERM "$RC_PID" 2>/dev/null || true
wait "$RC_PID" 2>/dev/null || true
printf 'auth-expired: token revoked\n' > "$RC_STAT"
out=$(env -u TMUX -u GEMINI_API_KEY -u GOOGLE_API_KEY -u GOOGLE_GENAI_USE_VERTEXAI AGENT_CLI=agy AGY_RC_STATUS_FILE="$RC_STAT" bash "$ROOT/gemini-login" --status 2>&1)
if [[ "$out" == *"EXPIRED"* ]]; then pass "gemini-login --status flags expired agy auth from daemon status"; else fail "gemini-login expired status: $out"; fi

# ── logs --grep filtering + host-status DF section ───────────────────────────
echo "logs --grep and host-status DF"
PATH="$TMP/bin:$PATH" bash "$ROOT/logs" plex --grep "error" -i > "$TMP/logs-grep.out" 2>&1
if grep -q "ERROR db locked" "$TMP/logs-grep.out" && grep -q "1 lines, filtered" "$TMP/logs-grep.out" && ! grep -q "hidden-title-line" "$TMP/logs-grep.out"; then
  pass "logs --grep -i filters sanitized lines without shell pipe"
else
  fail "logs --grep -i unexpected: $(cat "$TMP/logs-grep.out")"
fi
{ cat "$TMP/scan.txt"; echo '::DF::/boot vfat 1.2G/15G (8%) 13G|/mnt/cache zfs 200G/1.8T (12%) 1.6T|'; } > "$TMP/scan-df.txt"
cat > "$HS/fullbin/host" <<EOF
#!/bin/bash
[ "\$1" = sh ] || exit 1
cat "$TMP/scan-df.txt"
EOF
chmod +x "$HS/fullbin/host"
out=$(env -u DOCKER_HOST DOCKER_SOCK="$TMP/docker.sock" GEMINI_MD_SHARE="$TMP/share" PATH="$HS/fullbin:$PATH" bash "$ROOT/host-status" 2>&1)
if [[ "$out" == *"Disk & flash usage"* ]] && [[ "$out" == *"/mnt/cache zfs 200G/1.8T"* ]]; then
  pass "host-status includes disk & flash df usage"
else
  fail "host-status missing DF usage: $out"
fi

# ── v0.5.0: credential/auth guard, --selftest, reload wait, prompt-budget, upgrades, allowlist fuzz ──
echo "guard: credential and authentication file protection"
for cred in /root/.ssh/authorized_keys /root/.ssh/config /root/.git-credentials /root/.gitconfig /root/.netrc /root/.config/gh/hosts.yml /root/.docker/config.json; do
  out=$(agy_fw write_file "$cred")
  if printf '%s' "$out" | jq -e '.decision == "force_ask" and (.reason | contains("credential, SSH, or authentication"))' >/dev/null; then
    pass "agy write_file $cred -> force_ask"
  else
    fail "agy write_file $cred expected force_ask: $out"
  fi
  out=$(gemini_fw write_file "$cred")
  if printf '%s' "$out" | jq -e '.decision == "ask" and (.systemMessage | contains("credential, SSH, or authentication"))' >/dev/null; then
    pass "gemini write_file $cred -> ask"
  else
    fail "gemini write_file $cred expected ask: $out"
  fi
done
expect_ask 'echo "ssh-ed25519 AAAA" >> /root/.ssh/authorized_keys' "credential, SSH, or authentication"
expect_ask 'cp /tmp/creds /root/.git-credentials' "credential, SSH, or authentication"
expect_ask 'sed -i "s/a/b/" /root/.gitconfig' "credential, SSH, or authentication"
expect_ask 'echo "token" > /root/.netrc' "credential, SSH, or authentication"
expect_ask 'echo "{}" > /root/.docker/config.json' "credential, SSH, or authentication"
expect_ask 'cp /tmp/gh.yml /root/.config/gh/hosts.yml' "credential, SSH, or authentication"
expect_allowed 'cat /root/.gitconfig'

echo "guard: --selftest suppresses audit logging"
ST_LOG="$TMP/selftest-audit.log"
ST_STATE="$TMP/selftest-audit-state"
ST_ENV="$TMP/selftest-audit-env"
printf 'AUDIT_LOG=true\0' > "$ST_ENV"
: > "$ST_LOG"
out=$(printf '%s' '{"hookEventName":"PreToolUse","toolCall":{"id":"st1","name":"run_command","args":{"CommandLine":"wipefs /dev/sdb"}}}' \
  | GEMINI_AUDIT_SINK="$ST_LOG" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$ST_STATE" GEMINI_AUDIT_ENVIRON="$ST_ENV" \
    bash "$ROOT/gemini-guard" --selftest 2>/dev/null)
if printf '%s' "$out" | jq -e '.decision == "deny"' >/dev/null && [ ! -s "$ST_LOG" ]; then
  pass "gemini-guard --selftest enforces rules without writing fake alerts to audit log"
else
  fail "gemini-guard --selftest failed: out='$out' log='$(cat "$ST_LOG")'"
fi
out=$(printf '%s' '{"hookEventName":"PreToolUse","toolCall":{"id":"st2","name":"run_command","args":{"CommandLine":"wipefs /dev/sdb"}}}' \
  | GEMINI_AUDIT_SINK="$ST_LOG" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$ST_STATE" GEMINI_AUDIT_ENVIRON="$ST_ENV" \
    bash "$ROOT/gemini-guard" 2>/dev/null)
if printf '%s' "$out" | jq -e '.decision == "deny"' >/dev/null && grep -q 'guard-blocked' "$ST_LOG"; then
  pass "gemini-guard normal mode still logs guard-blocked to audit log"
else
  fail "gemini-guard normal mode audit failed: out='$out' log='$(cat "$ST_LOG")'"
fi

echo "doctor: reloading daemon status"
printf 'reloading\n' > "$TMP/rc-reloading.status"
cat > "$TMP/bin/fake-agy-stopped" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "--version" ]; then echo "1.5.28"; exit 0; fi
echo "Remote control daemon is not running"
exit 1
EOF
chmod +x "$TMP/bin/fake-agy-stopped"
out=$(PATH="$TMP/bin:$PATH" AGENT_CLI=agy AGY_BIN="$TMP/bin/fake-agy-stopped" \
  GEMINI_MD_SHARE="$ROOT" GEMINI_MD_DEST="$QDIR/GEMINI.md" ENVIRONMENT_MD_DEST="$TMP/ENVIRONMENT.md" \
  AGY_GLOBAL_GEMINI_MD="$QDIR/global/GEMINI.md" AGY_SETTINGS_FILE="$DDIR/agy-settings.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_HOOKS_FILE="$DDIR/hooks.json" \
  AGY_SKILLS_DIR="$DDIR/config/skills" AGY_NO_USERNS_FILE="$TMP/no-userns" \
  AGY_RC_STATUS_FILE="$TMP/rc-reloading.status" DOCKER_SOCK="$TMP/no-sock" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/doctor" --plain 2>&1 || true)
if [[ "$out" == *"[INFO] Remote Control daemon: reloading settings"* ]] && [[ "$out" != *"not running yet"* ]]; then
  pass "doctor reports reloading info instead of false warning during SIGHUP reload"
else
  fail "doctor reloading check failed: $out"
fi

echo "prompt-budget.sh: handles object denied_actions and splits CMD vs READ"
cat > "$TMP/bin/fake-agy-pb" <<'EOF'
#!/bin/bash
prompt="${2:-}"
case "$prompt" in
  *"How full are the disks"*|*"SMART health"*)
    printf '{"status":"SUCCESS","num_turns":2,"denied_actions":[{"action":"read_file(/host/boot/config/disk.cfg)"}]}\n' ;;
  *)
    printf '{"status":"SUCCESS","num_turns":1,"denied_actions":[]}\n' ;;
esac
EOF
chmod +x "$TMP/bin/fake-agy-pb"
out=$(PROMPT_BUDGET_AGY_BIN="$TMP/bin/fake-agy-pb" PROMPT_BUDGET_CONTAINER=plex bash "$ROOT/tests/prompt-budget.sh" 2>&1)
if [[ "$out" == *"command/other prompts=0, read_file prompts=2"* ]] && [[ "$out" == *"passed with 0 unexpected command prompts"* ]]; then
  pass "prompt-budget.sh handles object denied_actions and passes when only read_file prompted"
else
  fail "prompt-budget.sh object handling failed: $out"
fi
if PROMPT_BUDGET_AGY_BIN="$TMP/bin/fake-agy-pb" PROMPT_BUDGET_CONTAINER=plex bash "$ROOT/tests/prompt-budget.sh" --strict >/dev/null 2>&1; then
  fail "prompt-budget.sh --strict should fail on read_file prompts"
else
  pass "prompt-budget.sh --strict fails when read_file prompts occur"
fi
cat > "$TMP/bin/fake-agy-pb-cmd" <<'EOF'
#!/bin/bash
printf '{"status":"SUCCESS","num_turns":1,"denied_actions":[{"tool":"run_command","target":"host ls"}]}\n'
EOF
chmod +x "$TMP/bin/fake-agy-pb-cmd"
if PROMPT_BUDGET_AGY_BIN="$TMP/bin/fake-agy-pb-cmd" PROMPT_BUDGET_CONTAINER=plex bash "$ROOT/tests/prompt-budget.sh" >/dev/null 2>&1; then
  fail "prompt-budget.sh should fail on command denied_actions"
else
  pass "prompt-budget.sh fails when command prompt occurs"
fi

echo "upgrade paths (v0.2.x, v0.3.x) and backup rotation"
# v0.2.x: stamp 3, absent agentMode, 6-tool hooks.json without gemini-audit, GEMINI.md with Custom -> CUSTOM-RULES.md
UPG="$TMP/upgrade-test"; mkdir -p "$UPG/v02" "$UPG/v03" "$UPG/rot"
printf '{"permissions":{"allow":["command(docker ps)"]}}\n' > "$UPG/v02/settings.json"
bash "$ROOT/gemini-settings-merge" --agy-settings "$ROOT/agy/settings.json" "$UPG/v02/settings.json" > "$UPG/v02/m1.json"
bash "$ROOT/gemini-settings-merge" --agy-ensure-agent-mode "$UPG/v02/m1.json" > "$UPG/v02/m2.json"
if jq -e '.agentMode == "" and .permissions.allow == ["command(docker ps)"] and (.permissions.deny | index("command(mkfs)") != null)' "$UPG/v02/m2.json" >/dev/null; then
  pass "v0.2.x settings upgrade migrates agentMode, unions deny, preserves allow"
else
  fail "v0.2.x settings upgrade failed: $(cat "$UPG/v02/m2.json")"
fi
printf '{"gemini-guard":{"PreToolUse":[{"matcher":"run_command|write_file|edit_file|write_to_file|replace_file_content|multi_replace_file_content","hooks":[{"type":"command","command":"/usr/local/bin/gemini-guard"}]}]}}\n' > "$UPG/v02/hooks.json"
bash "$ROOT/gemini-settings-merge" --agy-hooks "$ROOT/agy/hooks.json" "$UPG/v02/hooks.json" > "$UPG/v02/hooks-m.json"
if jq -e 'has("gemini-guard") and has("gemini-audit") and (.["gemini-guard"].PreToolUse[0].matcher | contains("delete_file"))' "$UPG/v02/hooks-m.json" >/dev/null; then
  pass "v0.2.x hooks upgrade updates guard matcher and adds gemini-audit"
else
  fail "v0.2.x hooks upgrade failed: $(cat "$UPG/v02/hooks-m.json")"
fi
printf '# Old\n\n## Custom\n\nSee /workspace/CUSTOM-RULES.md for server notes.\n' > "$UPG/v02/GEMINI.md"
PATH="$TMP/bin:$PATH" GEMINI_MD_DEST="$UPG/v02/GEMINI.md" ENVIRONMENT_MD_DEST="$UPG/v02/ENVIRONMENT.md" \
  GEMINI_MD_SHARE="$ROOT" AGY_GLOBAL_GEMINI_MD="$UPG/v02/global.md" DOCKER_SOCK="$TMP/no-sock" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/generate-gemini-md.sh" >/dev/null 2>&1
if grep -q 'CUSTOM-RULES.md' "$UPG/v02/GEMINI.md" && [ -L "$UPG/v02/global.md" ]; then
  pass "v0.2.x/v0.3.x GEMINI.md upgrade preserves ## Custom and CUSTOM-RULES.md pointer"
else
  fail "upgrade lost CUSTOM-RULES.md pointer"
fi
# Rolling 3-backup cap in gemini-config:
printf '{"permissions":{"allow":["command(docker ps)"]}}\n' > "$UPG/rot/settings.json"
for m in strict request-review strict request-review strict; do
  GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$UPG/rot/settings.json" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
    bash "$ROOT/gemini-config" permission "$m" >/dev/null
done
if [ -f "$UPG/rot/settings.json.bak" ] && [ -f "$UPG/rot/settings.json.bak.1" ] && [ -f "$UPG/rot/settings.json.bak.2" ] && [ ! -e "$UPG/rot/settings.json.bak.3" ]; then
  pass "gemini-config backup rotation caps at 3 backups (.bak, .bak.1, .bak.2)"
else
  fail "gemini-config backup rotation unexpected: $(ls "$UPG/rot")"
fi

echo "guard: fuzz every shipped command(...) allow rule against redirects and pipes"
fuzz_fail=0
while IFS= read -r raw_rule; do
  inner="${raw_rule#command(}"; inner="${inner%)}"
  case "$inner" in
    regex:git\ -C*) cmd_base="git -C /workspace/notes status" ;;
    regex:*)        continue ;;
    *)              cmd_base="$inner" ;;
  esac
  for suffix in " > /root/.bashrc" " >> /workspace/hijack.txt" " | tee /workspace/hijack.txt" " | sh" " && git config --global credential.helper store" " && tar -xf /tmp/x.tar -C /root" " && install -m 600 /tmp/k ~/.ssh/authorized_keys"; do
    out=$(jq -cn --arg c "${cmd_base}${suffix}" '{hookEventName:"PreToolUse",toolCall:{id:"fz",name:"run_command",args:{CommandLine:$c}}}' \
      | MOUNTINFO="$TMP/mountinfo" bash "$ROOT/gemini-guard" --selftest 2>/dev/null)
    if printf '%s' "$out" | jq -e '.decision == "allow"' >/dev/null 2>&1; then
      fail "shipped allowlist fuzz bypass: [${cmd_base}${suffix}] returned allow!"
      fuzz_fail=1
    fi
  done
done < <(jq -r '.permissions.allow[] | select(startswith("command("))' "$ROOT/agy/settings.json")
[ "$fuzz_fail" -eq 0 ] && pass "every shipped command(...) allow rule blocks/prompts on redirects, tee, | sh, git config, tar -x, and install"

# ── v0.5.0-rc.2: permissions under umask 0000, repair, doctor check ──────────
echo "permissions: umask 0000, startup repair, and doctor check"
PDIR="$TMP/perms"
mkdir -p "$PDIR/home/.gemini/antigravity-cli" "$PDIR/home/.gemini/config" "$PDIR/home/.gemini/policies" "$PDIR/home/.ssh"
printf '{"permissions":{"allow":["command(docker ps)"]}}\n' > "$PDIR/home/.gemini/antigravity-cli/settings.json"
printf '{}\n' > "$PDIR/home/.gemini/config/hooks.json"
printf 'rule = 1\n' > "$PDIR/home/.gemini/policies/unraid-manager-allow.toml"
printf '{"access_token":"x"}\n' > "$PDIR/home/.gemini/oauth_creds.json"
printf 'PRIVATE\n' > "$PDIR/home/.ssh/id_ed25519"
printf 'ssh-ed25519 PUB\n' > "$PDIR/home/.ssh/id_ed25519.pub"
printf 'https://u:p@example.com\n' > "$PDIR/home/.git-credentials"
chmod 777 "$PDIR/home/.gemini" "$PDIR/home/.gemini/antigravity-cli" "$PDIR/home/.gemini/config" "$PDIR/home/.gemini/policies" "$PDIR/home/.ssh"
chmod 666 "$PDIR/home/.gemini/antigravity-cli/settings.json" "$PDIR/home/.gemini/config/hooks.json" \
  "$PDIR/home/.gemini/policies/unraid-manager-allow.toml" "$PDIR/home/.gemini/oauth_creds.json" \
  "$PDIR/home/.ssh/id_ed25519" "$PDIR/home/.ssh/id_ed25519.pub" "$PDIR/home/.git-credentials"

# doctor MUST fail (non-zero) when sensitive files are group/world-writable.
set +e
doc_perm_bad=$(DOCTOR_HOME_DIR="$PDIR/home" AGY_SETTINGS_FILE="$PDIR/home/.gemini/antigravity-cli/settings.json" \
  AGY_HOOKS_FILE="$PDIR/home/.gemini/config/hooks.json" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
  GEMINI_MD_SHARE="$ROOT" bash "$ROOT/doctor" --ci --plain 2>&1)
doc_perm_rc=$?
set -e
if [ "$doc_perm_rc" -ne 0 ] && [[ "$doc_perm_bad" == *"[FAIL] Sensitive files are group/world-writable"* ]]; then
  pass "doctor fails non-zero and lists group/world-writable sensitive files"
else
  fail "doctor did not fail on 0666 sensitive files (rc=$doc_perm_rc): $doc_perm_bad"
fi

# entrypoint startup repair tightens everything under umask 0000 and logs once.
rep_out=$( (umask 0000 && ENTRYPOINT_REPAIR_ONLY=1 ENTRYPOINT_HOME="$PDIR/home" bash "$ROOT/entrypoint.sh") 2>&1 )
if [[ "$rep_out" == *"Permissions: tightened"* ]] \
   && [ "$(stat -c '%a' "$PDIR/home/.gemini")" = "700" ] \
   && [ "$(stat -c '%a' "$PDIR/home/.ssh")" = "700" ] \
   && [ "$(stat -c '%a' "$PDIR/home/.gemini/antigravity-cli/settings.json")" = "600" ] \
   && [ "$(stat -c '%a' "$PDIR/home/.gemini/config/hooks.json")" = "600" ] \
   && [ "$(stat -c '%a' "$PDIR/home/.gemini/policies/unraid-manager-allow.toml")" = "600" ] \
   && [ "$(stat -c '%a' "$PDIR/home/.gemini/oauth_creds.json")" = "600" ] \
   && [ "$(stat -c '%a' "$PDIR/home/.ssh/id_ed25519")" = "600" ] \
   && [ "$(stat -c '%a' "$PDIR/home/.ssh/id_ed25519.pub")" = "644" ] \
   && [ "$(stat -c '%a' "$PDIR/home/.git-credentials")" = "600" ]; then
  pass "entrypoint permission repair tightens dirs to 0700, secrets to 0600, *.pub to 0644"
else
  fail "entrypoint permission repair failed: $rep_out"
fi
# Second run must be silent (nothing left to repair).
rep_out2=$(ENTRYPOINT_REPAIR_ONLY=1 ENTRYPOINT_HOME="$PDIR/home" bash "$ROOT/entrypoint.sh" 2>&1)
if [ -z "$rep_out2" ]; then
  pass "entrypoint permission repair is silent once permissions are already tight"
else
  fail "entrypoint permission repair was not idempotent: $rep_out2"
fi

# Every gemini-config write subcommand under umask 0000 MUST create 0600 files & backups and 0700 dir.
CFG_DIR="$PDIR/cfg-umask0"
CFG_FILE="$CFG_DIR/sub/settings.json"
(
  umask 0000
  export GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$CFG_FILE" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json"
  bash "$ROOT/gemini-config" add-allow "command(uptime)" >/dev/null
  bash "$ROOT/gemini-config" add-allow >/dev/null
  bash "$ROOT/gemini-config" permission strict >/dev/null
  bash "$ROOT/gemini-config" agent-mode default >/dev/null
  bash "$ROOT/gemini-config" remove-allow "command(uptime)" >/dev/null
  bash "$ROOT/gemini-config" reset-allow >/dev/null
)
if [ "$(stat -c '%a' "$CFG_DIR/sub")" = "700" ] \
   && [ "$(stat -c '%a' "$CFG_FILE")" = "600" ] \
   && [ "$(stat -c '%a' "$CFG_FILE.bak")" = "600" ] \
   && [ "$(stat -c '%a' "$CFG_FILE.bak.1")" = "600" ] \
   && [ "$(stat -c '%a' "$CFG_FILE.bak.2")" = "600" ]; then
  pass "all gemini-config subcommands under umask 0000 keep dir 0700 and settings/backups 0600"
else
  fail "gemini-config under umask 0000 left loose modes: $(stat -c '%a %n' "$CFG_DIR/sub" "$CFG_FILE"*)"
fi

# ── v0.5.0-rc.2: git config writes, archive extraction, ~/ shell startup ────
echo "guard: git config writes, archive extraction, and ~/ write verbs"
expect_ask 'git config --global credential.helper store' "Git configuration"
expect_ask 'git config --global user.name "Alice"' "Git configuration"
expect_ask 'git config --system core.editor vim' "Git configuration"
expect_ask 'git config --file ~/.gitconfig user.email a@b' "Git configuration"
expect_ask 'git config -f /root/.gitconfig --unset credential.helper' "Git configuration"
expect_ask 'git config set --global credential.helper store' "Git configuration"
expect_ask 'git config --global --list --add user.name Foo' "Git configuration"
expect_ask 'git -C /workspace/repo config core.hooksPath /tmp/hooks' "Git configuration"
expect_allowed 'git config --list'
expect_allowed 'git config -l'
expect_allowed 'git config --global --list'
expect_allowed 'git config --global -l'
expect_allowed 'git config --global --get user.name'
expect_allowed 'git config --file ~/.gitconfig --get user.name'

expect_ask 'tar -xf /tmp/payload.tar -C /root' "extracts an archive"
expect_ask 'tar -xf /tmp/payload.tar -C /' "extracts an archive"
expect_ask 'tar -xzf /tmp/payload.tar.gz -P' "extracts an archive"
expect_ask 'tar -xPf /tmp/a.tar' "extracts an archive"
expect_ask 'tar -xzPf /tmp/a.tar.gz' "extracts an archive"
expect_ask 'tar xPf /tmp/a.tar' "extracts an archive"
expect_ask 'tar xzPf /tmp/a.tar.gz' "extracts an archive"
expect_ask 'tar -xf /tmp/a.tar --absolute-names' "extracts an archive"
expect_ask 'tar -xf /tmp/a.tar --absolute' "extracts an archive"
expect_ask 'tar -xf /tmp/a.tar --abs' "extracts an archive"
expect_ask 'tar -xf /tmp/a.tar --ab' "extracts an archive"
expect_ask 'cd /root && tar xf /tmp/payload.tar' "extracts an archive"
expect_ask 'unzip /tmp/payload.zip -d /root' "extracts a zip archive"
expect_ask 'unzip /tmp/payload.zip -d /etc' "extracts a zip archive"
expect_ask 'unzip /tmp/payload.zip -d /host/boot' "flash drive"
expect_ask 'cpio -id < /tmp/x.cpio && cd /root' "extracts an archive"
expect_allowed 'tar -tf /tmp/payload.tar -C /root'
expect_allowed 'tar -tPf /tmp/a.tar'
expect_allowed 'tar -xf /tmp/payload.tar -C /tmp/work'
expect_allowed 'unzip -l /tmp/payload.zip -d /root'

expect_blocked 'cp /tmp/rc ~/.bashrc' "modifying security guardrail"
expect_blocked 'mv /tmp/rc ~/.profile' "modifying security guardrail"
expect_blocked 'ln -sf /tmp/rc ~/.bash_profile' "modifying security guardrail"
expect_ask 'install -m 600 /tmp/key ~/.ssh/authorized_keys' "credential, SSH, or authentication"
expect_ask 'ln -sf /tmp/key ~/.ssh/authorized_keys' "credential, SSH, or authentication"

