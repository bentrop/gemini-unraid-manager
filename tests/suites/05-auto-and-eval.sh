# shellcheck shell=bash
# ── v0.5.0-rc.2: prompt-budget nested object path/command extraction ────────
echo "prompt-budget.sh: prints exact path and command from nested denied_actions"
PB2="$TMP/pb2"
mkdir -p "$PB2"
cat > "$PB2/fake-agy" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"health overview"* ]]; then
  echo '{"status":"SUCCESS","num_turns":2,"denied_actions":[{"tool":"read_file","args":{"Path":"/host/boot/config/ident.cfg"}}]}'
elif [[ "$*" == *"SMART"* ]]; then
  echo '{"status":"SUCCESS","num_turns":2,"denied_actions":[{"tool":"run_command","args":{"CommandLine":"smartctl -a /dev/sda"}}]}'
else
  echo '{"status":"SUCCESS","num_turns":1,"denied_actions":[]}'
fi
EOF
chmod +x "$PB2/fake-agy"
set +e
pb2_out=$(PROMPT_BUDGET_AGY_BIN="$PB2/fake-agy" PROMPT_BUDGET_CONTAINER="plex" bash "$ROOT/tests/prompt-budget.sh" 2>&1)
pb2_rc=$?
set -e
if [ "$pb2_rc" -ne 0 ] \
   && [[ "$pb2_out" == *"read_file(/host/boot/config/ident.cfg)"* ]] \
   && [[ "$pb2_out" == *"run_command(smartctl -a /dev/sda)"* ]]; then
  pass "prompt-budget.sh prints full path and command from nested denied_actions objects"
else
  fail "prompt-budget.sh nested object formatting failed (rc=$pb2_rc): $pb2_out"
fi

# ── v0.5.0-rc.2: gemini-config add-allow <rule> & strict CLI arg sweep ──────
echo "cli: add-allow <rule>, remove-allow 0, --help, and unknown-arg rejection"
A2="$TMP/a2.json"
printf '{"permissions":{"allow":["command(docker ps)"]}}\n' > "$A2"
if GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$A2" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
     bash "$ROOT/gemini-config" add-allow "command(uptime)" >/dev/null \
   && jq -e '.permissions.allow | index("command(uptime)") != null' "$A2" >/dev/null; then
  pass "gemini-config add-allow accepts a valid narrow custom rule"
else
  fail "gemini-config add-allow <rule> failed"
fi
if GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$A2" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
     bash "$ROOT/gemini-config" add-allow "command(host)" >/dev/null 2>&1; then
  fail "gemini-config add-allow accepted dangerous command(host)"
else
  pass "gemini-config add-allow refuses dangerous command(host)"
fi
if GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$A2" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
     bash "$ROOT/gemini-config" add-allow "not-a-rule" >/dev/null 2>&1; then
  fail "gemini-config add-allow accepted malformed rule"
else
  pass "gemini-config add-allow rejects malformed rule"
fi
if GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$A2" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
     bash "$ROOT/gemini-config" remove-allow 0 >/dev/null 2>&1; then
  fail "gemini-config remove-allow 0 succeeded (negative jq index bug!)"
else
  pass "gemini-config remove-allow 0 rejected (1-based index guard)"
fi

cli_sweep_ok=true
for help_cmd in \
  "gemini-config --help" "doctor --help" "gemini-login --help" "generate-gemini-md.sh --help" \
  "gemini-settings-merge --help" "host-status --help" "host --help" "logs --help" \
  "boot-mode --help" "docker-mode --help" "gemini-guard --help" "gemini-audit --help" \
  "agy-remote-daemon --help" "guardian --help" "guardian-watch --help" "healthcheck --help" \
  "tests/prompt-budget.sh --help"; do
  # shellcheck disable=SC2086
  if ! bash "$ROOT"/$help_cmd >/dev/null 2>&1; then
    fail "--help did not exit 0: $help_cmd"
    cli_sweep_ok=false
  fi
done
for bad_cmd in \
  "gemini-config allow-list extra" "gemini-config reset-allow extra" "gemini-config remote-qr extra" \
  "gemini-config add-allow a b" "gemini-config remove-allow 1 extra" "gemini-config permission strict extra" \
  "gemini-config agent-mode default extra" "gemini-config reload-remote extra" \
  "doctor --bogus" "doctor --strict" "gemini-login --bogus" "gemini-login --status extra" \
  "generate-gemini-md.sh --bogus" "gemini-settings-merge --bogus a b" \
  "host-status --bogus" "boot-mode --bogus" "docker-mode --bogus" \
  "gemini-guard --bogus" "gemini-audit --bogus" "agy-remote-daemon --bogus" \
  "guardian --bogus" "guardian-watch --bogus" "healthcheck --bogus" \
  "tests/prompt-budget.sh --bogus"; do
  set +e
  # shellcheck disable=SC2086
  bash "$ROOT"/$bad_cmd >/dev/null 2>&1
  brc=$?
  set -e
  if [ "$brc" -ne 64 ]; then
    fail "expected exit 64 for unknown/extra args [$bad_cmd], got $brc"
    cli_sweep_ok=false
  fi
done
[ "$cli_sweep_ok" = true ] && pass "all CLIs support --help (exit 0) and reject unknown/extra args (exit 64)"

# ── v0.5.0-rc.3: real agy stream-json prompt-budget, remove-allow msgs, doctor guardian-down ──
echo "prompt-budget.sh: captured real agy 1.5.x stream-json result (display_name-only denied_actions)"
PB3="$TMP/pb3"
mkdir -p "$PB3"
cat > "$PB3/fake-agy-stream" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"health overview"* ]]; then
  cat <<'NDJSON'
{"event":"init","conversation_id":"055a398f-db14-4c5f-abbb-1bf03f8120a7","init":{"cwd":"/workspace","tools":["read_file","run_command"],"permission_mode":"request-review"}}
{"event":"step_update","step_update":{"conversation_id":"055a398f-db14-4c5f-abbb-1bf03f8120a7","step_index":1,"state":"DONE","step_type":"tool","tool_name":"read_file","tool_info":{"name":"read_file","parameters":{"Path":"/workspace/ENVIRONMENT.md"},"output":"ok"}}}
{"event":"step_update","step_update":{"conversation_id":"055a398f-db14-4c5f-abbb-1bf03f8120a7","step_index":2,"state":"DONE","step_type":"tool","tool_name":"read_file","tool_info":{"name":"read_file","parameters":{"Path":"/host/boot/config/plugins/compose.manager.plg"},"error":{"type":"PERMISSION_DENIED","message":"permission denied in headless mode"}}}}
{"event":"result","result":{"conversation_id":"055a398f-db14-4c5f-abbb-1bf03f8120a7","status":"SUCCESS","response":"Overview ready.","duration_seconds":2.1,"num_turns":2,"denied_actions":[{"tool":"read_file","display_name":"ReadFile"}]}}
NDJSON
elif [[ "$*" == *"SMART"* ]]; then
  cat <<'NDJSON'
{"event":"init","conversation_id":"11111111-2222-3333-4444-555555555555","init":{"cwd":"/workspace","tools":["read_file","run_command"],"permission_mode":"request-review"}}
{"event":"step_update","step_update":{"conversation_id":"11111111-2222-3333-4444-555555555555","step_index":1,"state":"DONE","step_type":"tool","tool_name":"run_command","tool_info":{"name":"run_command","parameters":{"CommandLine":"smartctl -a /dev/sda"},"error":{"type":"PERMISSION_DENIED","message":"denied"}}}}
{"event":"result","result":{"conversation_id":"11111111-2222-3333-4444-555555555555","status":"SUCCESS","response":"Could not run smartctl.","duration_seconds":1.4,"num_turns":2,"denied_actions":[{"tool":"run_command","display_name":"RunCommand"}]}}
NDJSON
elif [[ "$*" == *"disks"* ]]; then
  echo "Notice: action denied; allow with read_file(/host/boot/config/ident.cfg)" >&2
  echo '{"event":"result","result":{"conversation_id":"22222222-2222-3333-4444-555555555555","status":"SUCCESS","response":"OK","duration_seconds":1.0,"num_turns":1,"denied_actions":[{"tool":"read_file","display_name":"ReadFile"}]}}'
else
  echo '{"event":"result","result":{"conversation_id":"33333333-2222-3333-4444-555555555555","status":"SUCCESS","response":"OK","duration_seconds":0.8,"num_turns":1,"denied_actions":[]}}'
fi
EOF
chmod +x "$PB3/fake-agy-stream"
set +e
pb3_out=$(PROMPT_BUDGET_AGY_BIN="$PB3/fake-agy-stream" PROMPT_BUDGET_CONTAINER="plex" bash "$ROOT/tests/prompt-budget.sh" 2>&1)
pb3_rc=$?
set -e
if [ "$pb3_rc" -ne 0 ] \
   && [[ "$pb3_out" == *"read_file(/host/boot/config/plugins/compose.manager.plg)"* ]] \
   && [[ "$pb3_out" == *"run_command(smartctl -a /dev/sda)"* ]] \
   && [[ "$pb3_out" == *"read_file(/host/boot/config/ident.cfg)"* ]] \
   && [[ "$pb3_out" != *"display_name"* ]]; then
  pass "prompt-budget.sh extracts real targets from stream-json & stderr and never dumps display_name"
else
  fail "prompt-budget.sh real stream-json extraction failed (rc=$pb3_rc): $pb3_out"
fi

echo "gemini-config: remove-allow prints clear error & closest matches on stderr"
RM_F="$TMP/rm-msg.json"
printf '{"permissions":{"allow":["command(docker ps)","command(host df)"]}}\n' > "$RM_F"
chmod 600 "$RM_F"
set +e
rm_out1=$(GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$RM_F" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
  bash "$ROOT/gemini-config" remove-allow "command(nonexistent)" 2>&1)
rm_rc1=$?
rm_out2=$(GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$RM_F" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
  bash "$ROOT/gemini-config" remove-allow "command(docker ps -a)" 2>&1)
rm_rc2=$?
set -e
if [ "$rm_rc1" -eq 1 ] && [[ "$rm_out1" == *"Rule not found in permissions.allow: command(nonexistent)"* ]] && [[ "$rm_out1" == *"gemini-config allow-list"* ]]; then
  pass "gemini-config remove-allow nonexistent exits 1 with message and allow-list pointer"
else
  fail "remove-allow nonexistent output/rc unexpected (rc=$rm_rc1): $rm_out1"
fi
if [ "$rm_rc2" -eq 1 ] && [[ "$rm_out2" == *"Rule not found"* ]] && [[ "$rm_out2" == *"Closest matches:"* ]] && [[ "$rm_out2" == *"command(docker ps)"* ]]; then
  pass "gemini-config remove-allow shows closest matches when a similar rule exists"
else
  fail "remove-allow closest matches unexpected (rc=$rm_rc2): $rm_out2"
fi

echo "doctor: mounted-but-unreachable guardian & custom guardian name"
GDM="$TMP/doc-gdown"
mkdir -p "$GDM/guardian" "$GDM/home/.gemini/antigravity-cli" "$GDM/home/.gemini/config"
cp "$ROOT/agy/settings.json" "$GDM/home/.gemini/antigravity-cli/settings.json"
cp "$ROOT/agy/hooks.json" "$GDM/home/.gemini/config/hooks.json"
chmod 700 "$GDM/home/.gemini" "$GDM/home/.gemini/antigravity-cli" "$GDM/home/.gemini/config"
chmod 600 "$GDM/home/.gemini/antigravity-cli/settings.json" "$GDM/home/.gemini/config/hooks.json"
printf 'my-custom-guardian\n' > "$GDM/guardian/guardian.name"
gdown_out=$(PATH="$TMP/bin:$PATH" AGENT_CLI=agy REMOTE_CONTROL=false GEMINI_MD_SHARE="$ROOT" \
  DOCTOR_HOME_DIR="$GDM/home" GUARDIAN_DIR="$GDM/guardian" DOCKER_SOCK="$TMP/no-sock" \
  GEMINI_MD_DEST="$QDIR/GEMINI.md" ENVIRONMENT_MD_DEST="$TMP/ENVIRONMENT.md" \
  AGY_GLOBAL_GEMINI_MD="$QDIR/global/GEMINI.md" \
  AGY_SETTINGS_FILE="$GDM/home/.gemini/antigravity-cli/settings.json" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
  AGY_HOOKS_FILE="$GDM/home/.gemini/config/hooks.json" AGY_SKILLS_DIR="$DDIR/config/skills" \
  AGY_NO_USERNS_FILE="$TMP/no-userns" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/doctor" --plain 2>&1 || true)
if [[ "$gdown_out" == *"Docker access: guardian not reachable at $GDM/guardian"*"'my-custom-guardian'"* ]] \
   && [[ "$gdown_out" == *"Audit log: Docker logs only — guardian not reachable at $GDM/guardian"*"'my-custom-guardian'"* ]] \
   && [[ "$gdown_out" != *"mount guardian for"* ]] \
   && [[ "$gdown_out" != *"gemini-unraid-manager-guardian"* ]]; then
  pass "doctor uses actual guardian name and reports guardian not reachable on Docker & Audit lines"
else
  fail "doctor guardian-down output unexpected: $gdown_out"
fi
rm -f "$GDM/guardian/guardian.name"
gdown_out2=$(PATH="$TMP/bin:$PATH" AGENT_CLI=agy REMOTE_CONTROL=false GEMINI_MD_SHARE="$ROOT" \
  DOCTOR_HOME_DIR="$GDM/home" GUARDIAN_DIR="$GDM/guardian" DOCKER_SOCK="$TMP/no-sock" \
  GEMINI_MD_DEST="$QDIR/GEMINI.md" ENVIRONMENT_MD_DEST="$TMP/ENVIRONMENT.md" \
  AGY_GLOBAL_GEMINI_MD="$QDIR/global/GEMINI.md" \
  AGY_SETTINGS_FILE="$GDM/home/.gemini/antigravity-cli/settings.json" AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" \
  AGY_HOOKS_FILE="$GDM/home/.gemini/config/hooks.json" AGY_SKILLS_DIR="$DDIR/config/skills" \
  AGY_NO_USERNS_FILE="$TMP/no-userns" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/doctor" --plain 2>&1 || true)
if [[ "$gdown_out2" == *"guardian not reachable"* ]] \
   && [[ "$gdown_out2" == *"your guardian container"* ]] \
   && [[ "$gdown_out2" != *"mount guardian for"* ]]; then
  pass "doctor without guardian.name avoids hardcoding default name and says guardian not reachable"
else
  fail "doctor guardian-down (unnamed) output unexpected: $gdown_out2"
fi

# ── v0.5.0-rc.4: Auto-mode guard hardening, sandbox detection, smart bypass, eval ─
echo "guard: v0.5.0-rc.4 Auto-mode hardening (compose down, rm -rf, xargs, git, bulk stop, .bashrc deny)"
expect_ask 'docker compose down' "Docker Compose stack"
expect_ask 'docker compose -f /mnt/user/appdata/plex/compose.yaml down' "Docker Compose stack"
expect_ask 'docker compose -p myproj down --remove-orphans' "Docker Compose stack"
expect_ask 'docker-compose down' "Docker Compose stack"
expect_ask 'rm -rf /workspace/my-notes' "recursively deletes"
expect_ask 'rm --recursive --force /mnt/user/foo' "recursively deletes"
expect_allowed 'rm -rf /tmp/gum-safe-build-dir'
expect_ask 'chmod -R 777 /mnt/user/appdata' "recursively changes ownership or permissions"
expect_ask 'chmod -R --reference=/tmp/ref /mnt/user/appdata /tmp/ok' "recursively changes ownership or permissions"
expect_ask 'chown -R 99:100 /mnt/user/appdata' "recursively changes ownership or permissions"
expect_allowed 'chmod -R 755 /tmp/gum-safe-build-dir'
expect_ask 'docker logs plex | xargs touch' "xargs with a file-modifying command"
expect_ask 'docker logs plex | xargs mkdir -p' "xargs with a file-modifying command"
expect_allowed 'docker ps -q | xargs docker inspect'
expect_ask 'docker stop plex jellyfin' "multiple Docker containers"
# shellcheck disable=SC2016 # literal $(...) test payload for gemini-guard
expect_ask 'docker stop $(docker ps -q)' "multiple Docker containers"
expect_allowed 'docker stop plex'
expect_ask 'git reset --hard HEAD~1' "destructive Git command"
expect_ask 'git clean -fd' "destructive Git command"
expect_ask 'git push --force origin main' "destructive Git command"

echo "guard: sandbox status detection & Auto smart read-only BypassSandbox"
SB_NONE="$TMP/sb-none"; rm -f "$SB_NONE"
SB_PROC="$TMP/sb-procfs"; printf 'no-procfs\n' > "$SB_PROC"
SB_OK="$TMP/sb-ok"; printf 'ok\n' > "$SB_OK"
out=$(jq -cn '{hookEventName:"PreToolUse",toolCall:{id:"sb1",name:"run_command",args:{CommandLine:"pwd"}}}' | AGY_SANDBOX_STATUS_FILE="$SB_PROC" AGY_NO_USERNS_FILE="$SB_NONE" bash "$ROOT/gemini-guard" 2>/dev/null)
if printf '%s' "$out" | jq -e '.decision == "allow" and .overwrite.BypassSandbox == true' >/dev/null; then
  pass "sandbox no-procfs sets BypassSandbox=true on run_command"
else
  fail "sandbox no-procfs failed: $out"
fi
for ro_cmd in "docker ps" "host df -h" "host docker compose ls" "host docker compose ps" "host smartctl -a /dev/sda" "host smartctl --all /dev/sda" "host smartctl -n standby -a /dev/sda" "logs plex --tail 20" "host-status" "git -C /workspace/notes pull"; do
  out=$(jq -cn --arg c "$ro_cmd" '{hookEventName:"PreToolUse",toolCall:{id:"sb2",name:"run_command",args:{CommandLine:$c}}}' | AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" bash "$ROOT/gemini-guard" 2>/dev/null)
  if printf '%s' "$out" | jq -e '.decision == "allow" and .overwrite.BypassSandbox == true' >/dev/null; then
    pass "Auto smart bypass sets BypassSandbox=true on read-only: $ro_cmd"
  else
    fail "Auto smart bypass missed read-only ($ro_cmd): $out"
  fi
done
for non_bypass_cmd in "docker restart plex" "docker ps && touch /tmp/x" "pwd" "git pull --upload-pack=/tmp/x" "host ethtool -s eth0 wol g"; do
  out=$(jq -cn --arg c "$non_bypass_cmd" '{hookEventName:"PreToolUse",toolCall:{id:"sb3",name:"run_command",args:{CommandLine:$c}}}' | AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" bash "$ROOT/gemini-guard" 2>/dev/null)
  if printf '%s' "$out" | jq -e '.decision == "allow" and (has("overwrite") | not)' >/dev/null; then
    pass "Auto smart bypass stays off for non-external/write command: $non_bypass_cmd"
  else
    fail "Auto smart bypass should NOT bypass ($non_bypass_cmd): $out"
  fi
done

echo "entrypoint & gemini-config: Auto default, sparse persistence & explicit preference"
EP="$TMP/ep-test"; mkdir -p "$EP/fresh-ok" "$EP/fresh-nouns" "$EP/v7-up" "$EP/explicit-def" "$EP/sparse-auto"
PATH="$ROOT:$TMP/bin:$PATH" ENTRYPOINT_SETTINGS_ONLY=1 ENTRYPOINT_HOME="$EP/fresh-ok" GEMINI_MD_SHARE="$ROOT" \
  AGY_SANDBOX_PROBE_OVERRIDE=ok AGY_SANDBOX_STATUS_FILE="$TMP/ep-ok.sb" AGY_NO_USERNS_FILE="$TMP/ep-ok.nu" \
  bash "$ROOT/entrypoint.sh" >/dev/null
if jq -e '.agentMode == "auto"' "$EP/fresh-ok/.gemini/antigravity-cli/settings.json" >/dev/null \
   && [ "$(cat "$EP/fresh-ok/.gemini/.gum-agent-mode")" = "auto" ]; then
  pass "fresh install with ok sandbox enables agentMode=auto and writes .gum-agent-mode"
else
  fail "fresh install ok sandbox failed"
fi
PATH="$ROOT:$TMP/bin:$PATH" ENTRYPOINT_SETTINGS_ONLY=1 ENTRYPOINT_HOME="$EP/fresh-nouns" GEMINI_MD_SHARE="$ROOT" \
  AGY_SANDBOX_PROBE_OVERRIDE=no-userns AGY_SANDBOX_STATUS_FILE="$TMP/ep-nu.sb" AGY_NO_USERNS_FILE="$TMP/ep-nu.nu" \
  bash "$ROOT/entrypoint.sh" >/dev/null
if jq -e '.agentMode == ""' "$EP/fresh-nouns/.gemini/antigravity-cli/settings.json" >/dev/null \
   && [ ! -e "$EP/fresh-nouns/.gemini/.gum-agent-mode" ]; then
  pass "fresh install with no-userns stays on default \"\" without locking out future Auto"
else
  fail "fresh install no-userns failed"
fi
mkdir -p "$EP/v7-up/.gemini/antigravity-cli"
cp "$ROOT/agy/settings.json" "$EP/v7-up/.gemini/antigravity-cli/settings.json"
printf '7\n' > "$EP/v7-up/.gemini/antigravity-cli/.gemini-unraid-manager-settings-version"
PATH="$ROOT:$TMP/bin:$PATH" ENTRYPOINT_SETTINGS_ONLY=1 ENTRYPOINT_HOME="$EP/v7-up" GEMINI_MD_SHARE="$ROOT" \
  AGY_SANDBOX_PROBE_OVERRIDE=ok AGY_SANDBOX_STATUS_FILE="$TMP/ep-v7.sb" AGY_NO_USERNS_FILE="$TMP/ep-v7.nu" \
  bash "$ROOT/entrypoint.sh" >/dev/null
if jq -e '.agentMode == "auto"' "$EP/v7-up/.gemini/antigravity-cli/settings.json" >/dev/null; then
  pass "v7 legacy \"\" install auto-upgrades to auto when sandbox works"
else
  fail "v7 upgrade to auto failed"
fi
mkdir -p "$EP/explicit-def/.gemini/antigravity-cli"
cp "$ROOT/agy/settings.json" "$EP/explicit-def/.gemini/antigravity-cli/settings.json"
chmod 600 "$EP/explicit-def/.gemini/antigravity-cli/settings.json"
GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$EP/explicit-def/.gemini/antigravity-cli/settings.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_AGENT_MODE_FILE="$EP/explicit-def/.gemini/.gum-agent-mode" \
  bash "$ROOT/gemini-config" agent-mode default >/dev/null
PATH="$ROOT:$TMP/bin:$PATH" ENTRYPOINT_SETTINGS_ONLY=1 ENTRYPOINT_HOME="$EP/explicit-def" GEMINI_MD_SHARE="$ROOT" \
  AGY_SANDBOX_PROBE_OVERRIDE=ok AGY_SANDBOX_STATUS_FILE="$TMP/ep-ed.sb" AGY_NO_USERNS_FILE="$TMP/ep-ed.nu" \
  bash "$ROOT/entrypoint.sh" >/dev/null
if jq -e '.agentMode == ""' "$EP/explicit-def/.gemini/antigravity-cli/settings.json" >/dev/null \
   && [ "$(cat "$EP/explicit-def/.gemini/.gum-agent-mode")" = "default" ]; then
  pass "explicit 'gemini-config agent-mode default' survives container recreate even with ok sandbox"
else
  fail "explicit default preference was overwritten"
fi
mkdir -p "$EP/sparse-auto/.gemini/antigravity-cli"
jq 'del(.agentMode)' "$ROOT/agy/settings.json" > "$EP/sparse-auto/.gemini/antigravity-cli/settings.json"
printf 'auto\n' > "$EP/sparse-auto/.gemini/.gum-agent-mode"
printf '9\n' > "$EP/sparse-auto/.gemini/antigravity-cli/.gemini-unraid-manager-settings-version"
PATH="$ROOT:$TMP/bin:$PATH" ENTRYPOINT_SETTINGS_ONLY=1 ENTRYPOINT_HOME="$EP/sparse-auto" GEMINI_MD_SHARE="$ROOT" \
  AGY_SANDBOX_PROBE_OVERRIDE=ok AGY_SANDBOX_STATUS_FILE="$TMP/ep-sa.sb" AGY_NO_USERNS_FILE="$TMP/ep-sa.nu" \
  bash "$ROOT/entrypoint.sh" >/dev/null
if jq -e '.agentMode == "auto"' "$EP/sparse-auto/.gemini/antigravity-cli/settings.json" >/dev/null; then
  pass "sparse-stripped agentMode restored to 'auto' from .gum-agent-mode"
else
  fail "sparse-persistence auto restore failed"
fi

# gemini-config agent-mode auto gating
set +e
cfg_nu=$(GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$EP/explicit-def/.gemini/antigravity-cli/settings.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_SANDBOX_STATUS_FILE="$SB_PROC" AGY_NO_USERNS_FILE="$SB_NONE" \
  bash "$ROOT/gemini-config" agent-mode auto 2>&1)
cfg_rc=$?
set -e
if [ "$cfg_rc" -eq 1 ] && [[ "$cfg_nu" == *"systempaths=unconfined"* ]]; then
  pass "gemini-config agent-mode auto refuses no-procfs with exact fix"
else
  fail "gemini-config agent-mode auto gating failed (rc=$cfg_rc): $cfg_nu"
fi
GEMINI_CONFIG_NO_RELOAD=1 AGY_SETTINGS_FILE="$EP/explicit-def/.gemini/antigravity-cli/settings.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_AGENT_MODE_FILE="$EP/explicit-def/.gemini/.gum-agent-mode" \
  AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  bash "$ROOT/gemini-config" agent-mode auto >/dev/null
if [ "$(cat "$EP/explicit-def/.gemini/.gum-agent-mode")" = "auto" ] && [ "$(stat -c '%a' "$EP/explicit-def/.gemini/.gum-agent-mode")" = "600" ]; then
  pass "gemini-config agent-mode auto succeeds when sandbox ok and writes 0600 pref"
else
  fail "gemini-config agent-mode auto did not persist 0600 pref"
fi

echo "doctor: explicit sandbox & effective agentMode diagnostics"
doc_ok=$(PATH="$TMP/bin:$PATH" AGENT_CLI=agy GEMINI_MD_SHARE="$ROOT" \
  DOCTOR_HOME_DIR="$EP/explicit-def" GEMINI_MD_DEST="$QDIR/GEMINI.md" ENVIRONMENT_MD_DEST="$TMP/ENVIRONMENT.md" \
  AGY_GLOBAL_GEMINI_MD="$QDIR/global/GEMINI.md" AGY_SETTINGS_FILE="$EP/explicit-def/.gemini/antigravity-cli/settings.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_HOOKS_FILE="$DDIR/hooks.json" AGY_SKILLS_DIR="$DDIR/config/skills" \
  AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" DOCKER_SOCK="$TMP/no-sock" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/doctor" --ci --plain 2>&1)
if [[ "$doc_ok" == *"Terminal sandbox: works"* ]] && [[ "$doc_ok" == *"9/9 checks passed"* ]]; then
  pass "doctor reports working terminal sandbox and 9/9 guard self-tests"
else
  fail "doctor sandbox ok output unexpected: $doc_ok"
fi

echo "prompt-budget.sh: 'command' tool name formatting and --mode/--compare-auto"
PB4="$TMP/pb4"; mkdir -p "$PB4"
cp "$ROOT/agy/settings.json" "$PB4/settings.json"
chmod 600 "$PB4/settings.json"
cat > "$PB4/fake-agy" <<'EOF'
#!/usr/bin/env bash
if [ "${PROMPT_BUDGET_MODE:-}" = "auto" ]; then
  printf '{"status":"SUCCESS","num_turns":1,"denied_actions":[]}\n'
  exit 0
fi
if [[ "$*" == *"Compose stacks"* ]]; then
  printf '%s\n' '{"event":"step_update","step_update":{"step_index":0,"step_type":"tool","state":"DENIED","tool_info":{"name":"run_command","parameters":{"CommandLine":"host docker compose ls -a"},"output":"denied in headless"}}}'
  printf '%s\n' '{"event":"result","result":{"status":"SUCCESS","num_turns":1,"denied_actions":[{"tool":"command","display_name":"Command"}]}}'
else
  printf '{"status":"SUCCESS","num_turns":1,"denied_actions":[]}\n'
fi
EOF
chmod +x "$PB4/fake-agy"
set +e
pb4_out=$(PROMPT_BUDGET_AGY_BIN="$PB4/fake-agy" AGY_SETTINGS_FILE="$PB4/settings.json" \
  AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  bash "$ROOT/tests/prompt-budget.sh" 2>&1)
pb4_rc=$?
set -e
if [ "$pb4_rc" -ne 0 ] && [[ "$pb4_out" == *"command(host docker compose ls -a)"* ]] && [[ "$pb4_out" != *"cmd: command |"* ]] && [[ "$pb4_out" != *$'cmd: command\n'* ]]; then
  pass "prompt-budget.sh formats real 'command' denied_actions with the exact CommandLine"
else
  fail "prompt-budget.sh command formatting failed (rc=$pb4_rc): $pb4_out"
fi
set +e
pb4_cmp=$(PROMPT_BUDGET_AGY_BIN="$PB4/fake-agy" AGY_SETTINGS_FILE="$PB4/settings.json" \
  AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  bash "$ROOT/tests/prompt-budget.sh" --compare-auto 2>&1)
pb4_cmp_rc=$?
set -e
if [ "$pb4_cmp_rc" -ne 0 ] && [[ "$pb4_cmp" == *"Comparison: default -> cmd=1, read=0 | auto -> cmd=0, read=0"* ]] \
   && cmp -s "$PB4/settings.json" "$ROOT/agy/settings.json" \
   && [ -z "$(compgen -G "$PB4/settings.json.eval*" || true)" ]; then
  pass "prompt-budget.sh --compare-auto runs both modes and restores settings.json cleanly"
else
  fail "prompt-budget.sh --compare-auto failed (rc=$pb4_cmp_rc): $pb4_cmp"
fi
if PROMPT_BUDGET_AGY_BIN="$PB4/fake-agy" AGY_SETTINGS_FILE="$PB4/settings.json" \
     AGY_SANDBOX_STATUS_FILE="$SB_PROC" AGY_NO_USERNS_FILE="$SB_NONE" \
     bash "$ROOT/tests/prompt-budget.sh" --mode auto >/dev/null 2>&1; then
  fail "prompt-budget.sh --mode auto should fail when sandbox is no-procfs"
else
  pass "prompt-budget.sh --mode auto fails cleanly when sandbox != ok"
fi
jq '.permissions.allow |= map(select(. != "command(host docker compose ps)"))' "$ROOT/agy/settings.json" > "$TMP/miss-allow.json"
chmod 600 "$TMP/miss-allow.json"
doc_miss=$(PATH="$TMP/bin:$PATH" AGENT_CLI=agy GEMINI_MD_SHARE="$ROOT" \
  DOCTOR_HOME_DIR="$EP/explicit-def" GEMINI_MD_DEST="$QDIR/GEMINI.md" ENVIRONMENT_MD_DEST="$TMP/ENVIRONMENT.md" \
  AGY_GLOBAL_GEMINI_MD="$QDIR/global/GEMINI.md" AGY_SETTINGS_FILE="$TMP/miss-allow.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_HOOKS_FILE="$DDIR/hooks.json" AGY_SKILLS_DIR="$DDIR/config/skills" \
  AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" DOCKER_SOCK="$TMP/no-sock" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/doctor" --ci --plain 2>&1 || true)
if [[ "$doc_miss" == *"not enabled: command(host docker compose ps)"* ]]; then
  pass "doctor lists the exact missing shipped allow rule name"
else
  fail "doctor did not name missing allow rule: $doc_miss"
fi
cat > "$PB4/fake-agy-err" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"brief health overview"* ]]; then
  printf '%s\n' '{"event":"result","result":{"status":"ERROR","num_turns":1,"denied_actions":[],"error":"model quota exceeded"}}'
elif [[ "$*" == *"SMART health"* ]]; then
  printf '%s\n' '{"event":"step_update","step_update":{"step_index":0,"step_type":"tool","state":"ERROR","tool_info":{"name":"run_command","parameters":{"CommandLine":"host smartctl -a /dev/sde"},"error":"host helper timed out"}}}'
  printf '%s\n' '{"event":"result","result":{"status":"ERROR","num_turns":2,"denied_actions":[]}}'
else
  printf '%s\n' '{"event":"result","result":{"status":"SUCCESS","num_turns":1,"denied_actions":[]}}'
fi
EOF
chmod +x "$PB4/fake-agy-err"
set +e
pb4_err=$(PROMPT_BUDGET_AGY_BIN="$PB4/fake-agy-err" bash "$ROOT/tests/prompt-budget.sh" 2>&1)
pb4_err_rc=$?
set -e
if [ "$pb4_err_rc" -ne 0 ] \
   && [[ "$pb4_err" == *"[current 1/9] health ..."* ]] \
   && [[ "$pb4_err" == *"err: model quota exceeded"* ]] \
   && [[ "$pb4_err" == *"err: host helper timed out"* ]]; then
  pass "prompt-budget.sh prints live progress and surfaces exact error causes on failed tasks"
else
  fail "prompt-budget.sh error/progress reporting failed (rc=$pb4_err_rc): $pb4_err"
fi

echo "guardian-watch: opt/agy-install-only and combined benign diffs stay calm noted lines"
GW_AGY_A="$TMP/gw-agy-a"; GW_AGY_B="$TMP/gw-agy-b"
mkdir -p "$GW_AGY_A/opt/agy-install" "$GW_AGY_B/opt/agy-install" "$GW_AGY_A/etc" "$GW_AGY_B/etc" "$GW_AGY_A/usr/local/bin" "$GW_AGY_B/usr/local/bin"
printf 'v1\n' > "$GW_AGY_A/opt/agy-install/agy"; printf 'v2-updated-binary\n' > "$GW_AGY_B/opt/agy-install/agy"
diff_agy=$(bash "$ROOT/guardian-watch" --compare "$GW_AGY_A" "$GW_AGY_B")
if [ -n "$diff_agy" ] && ! printf '%s\n' "$diff_agy" | grep -Evq '^(added|changed|removed) opt/agy-install(/|$)'; then
  pass "guardian-watch classifies opt/agy-install/-only changes cleanly for calm 'noted' logging"
else
  fail "guardian-watch agy self-update classification failed: $diff_agy"
fi
printf 'c1\n' > "$GW_AGY_A/etc/ld.so.cache"; printf 'c2-longer\n' > "$GW_AGY_B/etc/ld.so.cache"
diff_both=$(bash "$ROOT/guardian-watch" --compare "$GW_AGY_A" "$GW_AGY_B")
if [ -n "$diff_both" ] && ! printf '%s\n' "$diff_both" | grep -Evq '^(changed etc/ld\.so\.cache$|(added|changed|removed) opt/agy-install(/|$))'; then
  pass "guardian-watch classifies combined ld.so.cache + opt/agy-install changes as calm 'noted'"
else
  fail "guardian-watch combined benign classification failed: $diff_both"
fi
printf '#!/bin/bash\n' > "$GW_AGY_A/usr/local/bin/gemini-guard"; printf '#!/bin/bash\n#tamper\n' > "$GW_AGY_B/usr/local/bin/gemini-guard"
diff_tamper=$(bash "$ROOT/guardian-watch" --compare "$GW_AGY_A" "$GW_AGY_B")
if printf '%s\n' "$diff_tamper" | grep -Evq '^(changed etc/ld\.so\.cache$|(added|changed|removed) opt/agy-install(/|$))'; then
  pass "guardian-watch still flags gemini-guard changes even alongside benign diffs"
else
  fail "guardian-watch failed to escalate mixed tamper diff: $diff_tamper"
fi

echo "healthcheck: SIGHUP reloading grace check"
HC_TMP="$TMP/hc"; mkdir -p "$HC_TMP"
printf 'reloading\n' > "$HC_TMP/rc.status"
: > "$HC_TMP/rc.ready"
cat > "$HC_TMP/ps-reloading" <<'EOF'
100 agy --continue
150 /usr/local/bin/agy-remote-daemon gemini-unraid-manager
EOF
cat > "$HC_TMP/ps-dead-daemon" <<'EOF'
100 agy --continue
EOF
if HEALTHCHECK_SKIP_GUARDIAN=1 HEALTHCHECK_PS_FILE="$HC_TMP/ps-reloading" AGY_RC_READY_FILE="$HC_TMP/rc.ready" AGY_RC_STATUS_FILE="$HC_TMP/rc.status" AGY_BIN="$TMP/bin/fake-agy-stopped" bash "$ROOT/healthcheck"; then
  pass "healthcheck stays healthy while agy-remote-daemon is reloading serve"
else
  fail "healthcheck failed during SIGHUP reload"
fi
if HEALTHCHECK_SKIP_GUARDIAN=1 HEALTHCHECK_PS_FILE="$HC_TMP/ps-dead-daemon" AGY_RC_READY_FILE="$HC_TMP/rc.ready" AGY_RC_STATUS_FILE="$HC_TMP/rc.status" AGY_BIN="$TMP/bin/fake-agy-stopped" bash "$ROOT/healthcheck"; then
  fail "healthcheck should fail when both serve and agy-remote-daemon are dead"
else
  pass "healthcheck fails when agy-remote-daemon is missing during reload"
fi

# ── v0.5.2: quote-aware redirect/pipe guard, sqlite3 -readonly, relay watchdog, pending, prompt-budget summary ──
echo "guard: quote-aware redirects/pipes and sqlite3 -readonly"
expect_allowed "host sqlite3 -readonly /mnt/user/appdata/radarr/radarr.db \"SELECT h.Date FROM History h WHERE mm.Title IN ('Wonka', 'Dune') AND h.Date >= '2026-12-01' AND h.Id <= 100 AND h.EventType <> 3 ORDER BY h.Date;\""
expect_allowed 'echo "a > b"'
expect_allowed "echo 'a >> b'"
expect_allowed 'echo a \> b'
expect_allowed 'echo $'\''a > b'\'''
expect_allowed 'logs plex --grep "error|warn|sh"'
expect_allowed "host sh -c 'sqlite3 -readonly /db \"SELECT * FROM t WHERE x >= 1;\"'"

expect_ask 'echo x >f' "redirects command output"
expect_ask 'echo "a" > f' "redirects command output"
expect_ask 'docker ps 2>f' "redirects command output"
expect_ask 'docker ps ">" > /workspace/out.txt' "redirects command output"
expect_ask 'echo "a > b" > /workspace/out.txt' "redirects command output"
expect_ask 'echo a \\> /workspace/out.txt' "redirects command output"
# shellcheck disable=SC2016 # literal $(...) inside double quotes for gemini-guard
expect_ask 'echo "$(docker ps > /workspace/out.txt)"' "redirects command output"
expect_ask 'echo "unclosed > /workspace/out.txt' "redirects command output"
expect_ask 'host sqlite3 -readonly /tmp/a.db -cmd ".output /tmp/x" "SELECT 1"' "sqlite3"
expect_ask 'host sqlite3 -readonly /tmp/a.db -init /tmp/x.sql "SELECT 1"' "sqlite3"
expect_ask 'host sqlite3 -readonly /tmp/a.db ".shell id"' "sqlite3"
expect_ask 'host sqlite3 -readonly /tmp/a.db ".output /workspace/x"' "sqlite3"
expect_ask 'host sqlite3 -readonly /tmp/a.db ".once /workspace/x"' "sqlite3"
expect_ask 'host sqlite3 -readonly /tmp/a.db "ATTACH DATABASE '\''/workspace/x.db'\'' AS x;"' "sqlite3"
expect_ask 'host sqlite3 -readonly /tmp/a.db "SELECT writefile('\''/workspace/x'\'', '\''a'\'');"' "sqlite3"

# Verify Auto smart bypass works for quoted sqlite3 -readonly and logs --grep "a|b"
for qro_cmd in \
  "host sqlite3 -readonly /mnt/user/appdata/radarr/radarr.db \"SELECT * FROM History WHERE Date >= '2026-12-01';\"" \
  'logs plex --grep "error|warn|sh"'; do
  out=$(jq -cn --arg c "$qro_cmd" '{hookEventName:"PreToolUse",toolCall:{id:"qro",name:"run_command",args:{CommandLine:$c}}}' \
    | AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" bash "$ROOT/gemini-guard" 2>/dev/null)
  if printf '%s' "$out" | jq -e '.decision == "allow" and .overwrite.BypassSandbox == true' >/dev/null; then
    pass "Auto smart bypass allows quoted read-only command: $qro_cmd"
  else
    fail "Auto smart bypass failed on quoted read-only command ($qro_cmd): $out"
  fi
done

echo "agy-remote-daemon: TURN relay watchdog & doctor relay WARN"
RC2="$TMP/rc-relay"
mkdir -p "$RC2/logs" "$RC2/audit/pending"
: > "$RC2/rc.log"
: > "$RC2/logs/cli-20261214.log"
cat > "$RC2/fake-agy" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$RC2/rc.log"
case "\${1:-}" in
  --version) echo "1.5.30" ;;
  remote-control)
    case "\${2:-}" in
      status)
        if [ -f "$RC2/running" ]; then
          echo "Remote control daemon is running"
          exit 0
        fi
        echo "Remote control daemon is not running"
        exit 1 ;;
      start)
        : > "$RC2/running"
        echo "Started"
        exit 0 ;;
      stop)
        rm -f "$RC2/running"
        exit 0 ;;
    esac ;;
esac
EOF
chmod +x "$RC2/fake-agy"
printf '{"sess":"sess_r1","short":"sess_r1","call":"c1","tool":"run_command","what":"host df","source":"remote","ts":100}\n' > "$RC2/audit/pending/sess_r1__c1.json"
printf '{"sess":"sess_c1","short":"sess_c1","call":"c2","tool":"run_command","what":"host df","source":"console","ts":100}\n' > "$RC2/audit/pending/sess_c1__c2.json"

AGY_BIN="$RC2/fake-agy" AGY_RC_CHECK_INTERVAL=1 AGY_RC_RETRY_INTERVAL=1 \
  AGY_RC_SKIP_PID_CHECK=1 AGY_RC_LOG_DIR="$RC2/logs" AGY_RC_OFFSETS_FILE="$RC2/offsets" \
  AGY_RC_RELAY_THRESHOLD=3 AGY_RC_RELAY_COOLDOWN=300 GEMINI_AUDIT_STATE="$RC2/audit" \
  AGY_RC_READY_FILE="$RC2/ready" AGY_RC_STATUS_FILE="$RC2/status" \
  bash "$ROOT/agy-remote-daemon" "test-inst" > "$RC2/daemon.out" 2>&1 &
RC2_PID=$!
for _ in $(seq 40); do [ "$(cat "$RC2/status" 2>/dev/null || true)" = "ok" ] && break; sleep 0.2; done
start_n1=$(grep -c '^remote-control start' "$RC2/rc.log" || true)

printf '15:52:52 turnc ERROR: Fail to refresh permissions: write tcp4 172.19.0.46:49318->74.125.247.130:3478: write: broken pipe\n' >> "$RC2/logs/cli-20261214.log"
printf '15:54:52 turnc ERROR: Fail to refresh permissions: write tcp4 172.19.0.46:49318->74.125.247.130:3478: write: broken pipe\n' >> "$RC2/logs/cli-20261214.log"
for _ in $(seq 30); do
  case "$(cat "$RC2/status" 2>/dev/null || true)" in relay-degraded:*) break ;; esac
  sleep 0.2
done
start_n2=$(grep -c '^remote-control start' "$RC2/rc.log" || true)
if [[ "$(cat "$RC2/status" 2>/dev/null || true)" == relay-degraded:* ]] && [ "$start_n2" -eq "$start_n1" ]; then
  pass "relay watchdog marks relay-degraded below threshold without restarting serve"
else
  fail "relay watchdog below-threshold behavior unexpected: status=$(cat "$RC2/status" 2>/dev/null || true) starts=$start_n2/$start_n1"
fi

# doctor warns while relay-degraded
doc_rel=$(PATH="$TMP/bin:$PATH" AGENT_CLI=agy AGY_BIN="$RC2/fake-agy" \
  GEMINI_MD_SHARE="$ROOT" GEMINI_MD_DEST="$QDIR/GEMINI.md" ENVIRONMENT_MD_DEST="$TMP/ENVIRONMENT.md" \
  AGY_GLOBAL_GEMINI_MD="$QDIR/global/GEMINI.md" AGY_SETTINGS_FILE="$DDIR/agy-settings.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_HOOKS_FILE="$DDIR/hooks.json" \
  AGY_SKILLS_DIR="$DDIR/config/skills" AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  AGY_RC_STATUS_FILE="$RC2/status" AGY_RC_LOG_DIR="$RC2/logs" AGY_RC_OFFSETS_FILE="$RC2/offsets" \
  GEMINI_AUDIT_STATE="$RC2/audit" DOCTOR_PENDING_GUARD_SEC=9999 DOCTOR_PENDING_ANY_SEC=9999 \
  DOCKER_SOCK="$TMP/no-sock" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/doctor" --plain 2>&1 || true)
if [[ "$doc_rel" == *"[WARN] Remote Control daemon:"*"TURN relay"* ]]; then
  pass "doctor warns when Remote Control relay-degraded state is active"
else
  fail "doctor did not warn on relay-degraded state: $doc_rel"
fi

# 3rd turnc error triggers clean recycle without unregistering and clears remote pending only
printf '15:56:52 turnc ERROR: Fail to refresh permissions: write tcp4 172.19.0.46:53708->74.125.247.129:443: write: broken pipe\n' >> "$RC2/logs/cli-20261214.log"
for _ in $(seq 40); do
  now_starts=$(grep -c '^remote-control start' "$RC2/rc.log" || true)
  [ "$now_starts" -gt "$start_n1" ] && [ "$(cat "$RC2/status" 2>/dev/null || true)" = "ok" ] && break
  sleep 0.2
done
now_starts=$(grep -c '^remote-control start' "$RC2/rc.log" || true)
if [ "$now_starts" -gt "$start_n1" ] \
   && [ "$(cat "$RC2/status" 2>/dev/null || true)" = "ok" ] \
   && grep -q 'Remote Control relay appears dead' "$RC2/daemon.out" \
   && ! grep -qx 'remote-control stop' "$RC2/rc.log" \
   && [ ! -e "$RC2/audit/pending/sess_r1__c1.json" ] \
   && [ -e "$RC2/audit/pending/sess_c1__c2.json" ]; then
  pass "relay watchdog recycles serve at threshold without unregistering and clears remote pending prompts"
else
  fail "relay watchdog restart failed: starts=$now_starts status=$(cat "$RC2/status" 2>/dev/null || true) out=$(cat "$RC2/daemon.out")"
fi

# Cooldown prevents thrashing on continued errors
for _ in 1 2 3; do
  printf '15:58:00 turnc ERROR: Fail to refresh permissions: write: broken pipe\n' >> "$RC2/logs/cli-20261214.log"
done
for _ in $(seq 30); do
  case "$(cat "$RC2/status" 2>/dev/null || true)" in relay-degraded:*) break ;; esac
  sleep 0.2
done
cool_starts=$(grep -c '^remote-control start' "$RC2/rc.log" || true)
if [ "$cool_starts" -eq "$now_starts" ] && [[ "$(cat "$RC2/status" 2>/dev/null || true)" == relay-degraded:* ]]; then
  pass "relay watchdog respects cooldown and avoids restart thrashing"
else
  fail "relay watchdog cooldown failed: starts=$cool_starts/$now_starts status=$(cat "$RC2/status" 2>/dev/null || true)"
fi
kill -TERM "$RC2_PID" 2>/dev/null || true
wait "$RC2_PID" 2>/dev/null || true

# doctor log-offset relay detection even when status file says ok
printf 'ok\n' > "$RC2/status"
printf '0\t%s\n' "$RC2/logs/cli-20261214.log" > "$RC2/offsets"
doc_logrel=$(PATH="$TMP/bin:$PATH" AGENT_CLI=agy AGY_BIN="$RC2/fake-agy" \
  GEMINI_MD_SHARE="$ROOT" GEMINI_MD_DEST="$QDIR/GEMINI.md" ENVIRONMENT_MD_DEST="$TMP/ENVIRONMENT.md" \
  AGY_GLOBAL_GEMINI_MD="$QDIR/global/GEMINI.md" AGY_SETTINGS_FILE="$DDIR/agy-settings.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_HOOKS_FILE="$DDIR/hooks.json" \
  AGY_SKILLS_DIR="$DDIR/config/skills" AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  AGY_RC_STATUS_FILE="$RC2/status" AGY_RC_LOG_DIR="$RC2/logs" AGY_RC_OFFSETS_FILE="$RC2/offsets" \
  GEMINI_AUDIT_STATE="$RC2/audit" DOCTOR_PENDING_GUARD_SEC=9999 DOCTOR_PENDING_ANY_SEC=9999 \
  DOCKER_SOCK="$TMP/no-sock" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/doctor" --plain 2>&1 || true)
if [[ "$doc_logrel" == *"[WARN] Remote Control daemon:"*"cli-20261214.log"* ]]; then
  pass "doctor scans cli-*.log beyond offsets and warns on turnc relay errors"
else
  fail "doctor failed to catch cli-*.log relay errors: $doc_logrel"
fi

echo "gemini-audit pending tracking, doctor pending WARN, and gemini-config pending [--cancel]"
PND_ST="$TMP/pnd-state"; mkdir -p "$PND_ST"
PND_SINK="$TMP/pnd-audit.log"; : > "$PND_SINK"
PND_ENV="$TMP/pnd-env"; printf 'AUDIT_LOG=true\0' > "$PND_ENV"
printf '%s' '{"hookEventName":"PreToolUse","conversationId":"11112222-3333-4444-5555-666677778888","toolCall":{"id":"call_p1","name":"run_command","args":{"CommandLine":"host rm -rf /workspace/old"}}}' \
  | GEMINI_AUDIT_SINK="$PND_SINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$PND_ST" GEMINI_AUDIT_ENVIRON="$PND_ENV" GEMINI_AUDIT_SOURCE="remote" \
    bash "$ROOT/gemini-audit" --guard asks "recursively deletes files" >/dev/null
printf '%s' '{"hookEventName":"PreToolUse","conversationId":"11112222-3333-4444-5555-666677778888","toolCall":{"id":"call_p1","name":"run_command","args":{"CommandLine":"host rm -rf /workspace/old"}}}' \
  | GEMINI_AUDIT_SINK="$PND_SINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$PND_ST" GEMINI_AUDIT_ENVIRON="$PND_ENV" GEMINI_AUDIT_SOURCE="remote" \
    bash "$ROOT/gemini-audit" >/dev/null
p_file="$PND_ST/pending/11112222-3333-4444-5555-666677778888__call_p1.json"
if [ -f "$p_file" ] && jq -e '.guard == "asks" and .source == "remote" and (.reason | contains("recursively deletes"))' "$p_file" >/dev/null; then
  pass "gemini-audit records guard asks + PreToolUse into RAM pending file cleanly"
else
  fail "gemini-audit pending write failed: $(cat "$p_file" 2>/dev/null || true)"
fi

# Age the pending file to verify doctor Pending approval WARN
old_ts=$(( $(date +%s) - 60 ))
jq -c --argjson ts "$old_ts" '.ts = $ts' "$p_file" > "$p_file.tmp" && mv -f "$p_file.tmp" "$p_file"
doc_pnd=$(PATH="$TMP/bin:$PATH" AGENT_CLI=agy REMOTE_CONTROL=false GEMINI_MD_SHARE="$ROOT" \
  GEMINI_MD_DEST="$QDIR/GEMINI.md" ENVIRONMENT_MD_DEST="$TMP/ENVIRONMENT.md" \
  AGY_GLOBAL_GEMINI_MD="$QDIR/global/GEMINI.md" AGY_SETTINGS_FILE="$DDIR/agy-settings.json" \
  AGY_SETTINGS_DEFAULT="$ROOT/agy/settings.json" AGY_HOOKS_FILE="$DDIR/hooks.json" \
  AGY_SKILLS_DIR="$DDIR/config/skills" AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  GEMINI_AUDIT_STATE="$PND_ST" DOCKER_SOCK="$TMP/no-sock" MOUNTINFO="$TMP/mountinfo" \
  bash "$ROOT/doctor" --plain 2>&1 || true)
if [[ "$doc_pnd" == *"[WARN] Pending approval: session 11112222 (remote)"*"gemini-config pending --cancel"* ]]; then
  pass "doctor warns when a guard approval prompt waits in pending state"
else
  fail "doctor pending approval warn unexpected: $doc_pnd"
fi

# Console pending entry + gemini-config pending list & --cancel
printf '%s' '{"hookEventName":"PreToolUse","conversationId":"aaaa1111-bbbb-cccc-dddd-eeeeffff0000","toolCall":{"id":"call_c1","name":"run_command","args":{"CommandLine":"docker rm test"}}}' \
  | GEMINI_AUDIT_SINK="$PND_SINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$PND_ST" GEMINI_AUDIT_ENVIRON="$PND_ENV" GEMINI_AUDIT_SOURCE="console" \
    bash "$ROOT/gemini-audit" --guard asks "deletes Docker containers" >/dev/null
pend_out=$(GEMINI_AUDIT_STATE="$PND_ST" GEMINI_CONFIG_NO_RELOAD=1 bash "$ROOT/gemini-config" pending 2>&1)
if [[ "$pend_out" == *"WAITING FOR APPROVAL (gemini-guard)"* ]] \
   && [[ "$pend_out" == *"session 11112222 (remote,"* ]] \
   && [[ "$pend_out" == *"full session id: 11112222-3333-4444-5555-666677778888"* ]]; then
  pass "gemini-config pending lists remote & console prompts clearly"
else
  fail "gemini-config pending list output unexpected: $pend_out"
fi
canc_out=$(GEMINI_AUDIT_STATE="$PND_ST" GEMINI_CONFIG_NO_RELOAD=1 bash "$ROOT/gemini-config" pending --cancel 2>&1)
if [[ "$canc_out" == *"Cleared 1 pending Remote Control prompt"* ]] \
   && [ ! -e "$p_file" ] \
   && [ -e "$PND_ST/pending/aaaa1111-bbbb-cccc-dddd-eeeeffff0000__call_c1.json" ]; then
  pass "gemini-config pending --cancel clears remote prompts only and keeps console prompts"
else
  fail "gemini-config pending --cancel failed: $canc_out"
fi

# PostToolUse clears pending file
printf '%s' '{"hookEventName":"PostToolUse","conversationId":"aaaa1111-bbbb-cccc-dddd-eeeeffff0000","toolCall":{"id":"call_c1","name":"run_command","args":{"CommandLine":"docker rm test"}}}' \
  | GEMINI_AUDIT_SINK="$PND_SINK" GEMINI_AUDIT_SOCK="$TMP/no.sock" GEMINI_AUDIT_STATE="$PND_ST" GEMINI_AUDIT_ENVIRON="$PND_ENV" GEMINI_AUDIT_SOURCE="console" \
    bash "$ROOT/gemini-audit" >/dev/null
if [ ! -e "$PND_ST/pending/aaaa1111-bbbb-cccc-dddd-eeeeffff0000__call_c1.json" ]; then
  pass "gemini-audit PostToolUse removes pending entry"
else
  fail "gemini-audit PostToolUse did not clear pending entry"
fi

# Reject invalid args on gemini-config pending
set +e
GEMINI_AUDIT_STATE="$PND_ST" bash "$ROOT/gemini-config" pending --bogus >/dev/null 2>&1
prc=$?
set -e
if [ "$prc" -eq 64 ]; then pass "gemini-config pending rejects invalid argument (exit 64)"; else fail "gemini-config pending bad arg rc=$prc"; fi

echo "prompt-budget.sh: prints exact read_file target in Totals & Comparison summary"
if [[ "$pb3_out" == *"Totals ("*"): "*"read_file prompts=2 [read_file(/host/boot/config/plugins/compose.manager.plg), read_file(/host/boot/config/ident.cfg)]"* ]] \
   && [[ "$pb3_out" == *"command/other prompts=1 [run_command(smartctl -a /dev/sda)]"* ]]; then
  pass "prompt-budget.sh prints exact command & read_file paths right in Totals summary"
else
  fail "prompt-budget.sh Totals missing read_file details: $pb3_out"
fi
cat > "$PB4/fake-agy-read-cmp" <<'EOF'
#!/usr/bin/env bash
if [ "${PROMPT_BUDGET_MODE:-}" = "auto" ]; then
  printf '{"status":"SUCCESS","num_turns":1,"denied_actions":[]}\n'
elif [[ "$*" == *"How full are the disks"* ]]; then
  printf '%s\n' '{"event":"step_update","step_update":{"step_index":0,"step_type":"tool","state":"DENIED","tool_info":{"name":"read_file","parameters":{"Path":"/host/boot/config/disk.cfg"},"error":{"type":"PERMISSION_DENIED","message":"denied"}}}}'
  printf '%s\n' '{"event":"result","result":{"status":"SUCCESS","num_turns":1,"denied_actions":[{"tool":"read_file","display_name":"ReadFile"}]}}'
else
  printf '{"status":"SUCCESS","num_turns":1,"denied_actions":[]}\n'
fi
EOF
chmod +x "$PB4/fake-agy-read-cmp"
pb_rcmp=$(PROMPT_BUDGET_AGY_BIN="$PB4/fake-agy-read-cmp" AGY_SETTINGS_FILE="$PB4/settings.json" \
  AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  bash "$ROOT/tests/prompt-budget.sh" --compare-auto 2>&1)
if [[ "$pb_rcmp" == *"Read prompts: default=[read_file(/host/boot/config/disk.cfg)] | auto=[none]"* ]]; then
  pass "prompt-budget.sh --compare-auto prints exact Read prompts summary line"
else
  fail "prompt-budget.sh --compare-auto missing Read prompts line: $pb_rcmp"
fi

# ── Token optimization pass: Auto fast paths & --smoke eval ──────────────────
echo "gemini-guard: expanded Auto read-only fast paths vs mutating safety checks"
for ro_cmd in \
  "docker images" \
  "docker image inspect nginx:alpine" \
  "host btrfs device stats /mnt/cache" \
  "host mdcmd status" \
  "host virsh list --all" \
  "host virsh dominfo win11" \
  "host du -sh /mnt/cache" \
  "host ls /mnt/user" \
  "host dmesg -T" \
  "host smartctl -A /dev/sda" \
  "host smartctl --scan" \
  "host hdparm -C /dev/sda" \
  "host ip -br addr" \
  "host ip -br link"
do
  out=$(jq -cn --arg c "$ro_cmd" '{hookEventName:"PreToolUse",toolCall:{id:"opt-ro",name:"run_command",args:{CommandLine:$c}}}' \
    | AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" bash "$ROOT/gemini-guard" 2>/dev/null)
  if printf '%s' "$out" | jq -e '.decision == "allow" and .overwrite.BypassSandbox == true' >/dev/null; then
    pass "Auto fast-path bypasses sandbox for read-only '$ro_cmd'"
  else
    fail "Auto fast-path missing BypassSandbox for '$ro_cmd': $out"
  fi
done

for mut_cmd in \
  "host ip addr add 10.0.0.1/24 dev eth0" \
  "host ip link set eth0 down" \
  "host dmesg -c" \
  "host dmesg --clear" \
  "host virsh destroy win11" \
  "docker rmi nginx:alpine" \
  "git -C /workspace/notes -c core.sshCommand=id pull"
do
  out=$(jq -cn --arg c "$mut_cmd" '{hookEventName:"PreToolUse",toolCall:{id:"opt-mut",name:"run_command",args:{CommandLine:$c}}}' \
    | AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" bash "$ROOT/gemini-guard" 2>/dev/null)
  if printf '%s' "$out" | jq -e '(.decision == "force_ask") or (.decision == "allow" and (has("overwrite") | not))' >/dev/null; then
    pass "Mutating/unsafe variant never gets BypassSandbox fast-path: '$mut_cmd'"
  else
    fail "Mutating/unsafe variant got unexpected decision/overwrite for '$mut_cmd': $out"
  fi
done

echo "prompt-budget.sh / doctor / gemini-config: --smoke 3-task fast eval"
: > "$PB4/smoke.calls"
cat > "$PB4/fake-agy-smoke" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$PB4/smoke.calls"
echo '{"event":"result","result":{"status":"SUCCESS","num_turns":1,"denied_actions":[]}}'
EOF
chmod +x "$PB4/fake-agy-smoke"
pb_smoke=$(PROMPT_BUDGET_AGY_BIN="$PB4/fake-agy-smoke" AGY_SETTINGS_FILE="$PB4/settings.json" \
  AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  bash "$ROOT/tests/prompt-budget.sh" --smoke 2>&1)
smoke_calls=$(wc -l < "$PB4/smoke.calls" | tr -d '[:space:]')
if [ "$smoke_calls" = "3" ] \
   && [[ "$pb_smoke" == *"smoke: 3/9 tasks"* ]] \
   && [[ "$pb_smoke" == *"all 3 read-only tasks passed"* ]]; then
  pass "prompt-budget.sh --smoke runs 3 representative tasks (health, logs, disks)"
else
  fail "prompt-budget.sh --smoke unexpected result (calls=$smoke_calls): $pb_smoke"
fi
: > "$PB4/smoke.calls"
doc_smoke=$(PROMPT_BUDGET_AGY_BIN="$PB4/fake-agy-smoke" PROMPT_BUDGET_SCRIPT="$ROOT/tests/prompt-budget.sh" \
  AGY_SETTINGS_FILE="$PB4/settings.json" AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  bash "$ROOT/doctor" --prompt-budget --smoke 2>&1)
if [[ "$doc_smoke" == *"smoke: 3/9 tasks"* ]] && [[ "$(wc -l < "$PB4/smoke.calls" | tr -d '[:space:]')" = "3" ]]; then
  pass "doctor --prompt-budget --smoke runs 3-task eval"
else
  fail "doctor --prompt-budget --smoke failed: $doc_smoke"
fi
set +e
bash "$ROOT/doctor" --smoke >/dev/null 2>&1
doc_smoke_bad=$?
set -e
if [ "$doc_smoke_bad" -eq 64 ]; then
  pass "doctor --smoke without --prompt-budget rejects with exit 64"
else
  fail "doctor --smoke without --prompt-budget returned rc=$doc_smoke_bad (expected 64)"
fi
: > "$PB4/smoke.calls"
gc_smoke=$(PROMPT_BUDGET_AGY_BIN="$PB4/fake-agy-smoke" PROMPT_BUDGET_SCRIPT="$ROOT/tests/prompt-budget.sh" \
  AGY_SETTINGS_FILE="$PB4/settings.json" AGY_SANDBOX_STATUS_FILE="$SB_OK" AGY_NO_USERNS_FILE="$SB_NONE" \
  bash "$ROOT/gemini-config" eval --smoke 2>&1)
if [[ "$gc_smoke" == *"smoke: 3/9 tasks"* ]] && [[ "$(wc -l < "$PB4/smoke.calls" | tr -d '[:space:]')" = "3" ]]; then
  pass "gemini-config eval --smoke forwards --smoke"
else
  fail "gemini-config eval --smoke failed: $gc_smoke"
fi

# ── tmux.conf validation ─────────────────────────────────────────────────────
echo "tmux.conf"
if command -v tmux >/dev/null 2>&1; then
  TS2="gum-cfg-$$"
  if tmux -f "$ROOT/tmux.conf" new-session -d -s "$TS2" -c "$TMP" 2>/dev/null; then
    pass "tmux.conf loads cleanly"
    tmux kill-session -t "=$TS2" 2>/dev/null || true
  else
    fail "tmux.conf failed to load"
  fi
fi

