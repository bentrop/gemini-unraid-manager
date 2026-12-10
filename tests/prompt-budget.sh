#!/bin/bash
# tests/prompt-budget.sh — headless read-only prompt-budget regression eval.
#
# Runs a suite of everyday read-only Unraid admin questions through
# `agy -p --output-format json` inside a signed-in container (or with
# GEMINI_API_KEY) and checks that each task finishes with status "SUCCESS"
# and ZERO denied_actions (i.e. zero approval prompts required for routine
# read-only work, without allowing generic filters or output redirects).
#
# Usage:
#   bash tests/prompt-budget.sh                  # run all 9 read-only tasks
#   PROMPT_BUDGET_CONTAINER=plex bash tests/prompt-budget.sh
#   PROMPT_BUDGET_TIMEOUT=90 bash tests/prompt-budget.sh
set -uo pipefail

if ! command -v agy >/dev/null 2>&1; then
  echo "prompt-budget: 'agy' not found in PATH (run inside a signed-in gemini-unraid-manager container)." >&2
  exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "prompt-budget: 'jq' is required." >&2
  exit 2
fi

TIMEOUT="${PROMPT_BUDGET_TIMEOUT:-120}"
SAMPLE_CTR="${PROMPT_BUDGET_CONTAINER:-}"
if [ -z "$SAMPLE_CTR" ] && command -v docker >/dev/null 2>&1; then
  SAMPLE_CTR=$(docker ps -a --format '{{.Names}}' 2>/dev/null | head -1 || true)
fi
SAMPLE_CTR="${SAMPLE_CTR:-gemini-unraid-manager}"

TASKS=(
  "health|Give me a brief health overview of this server (containers, host summary, any obvious issues). Read-only only."
  "unhealthy|Check if any Docker containers are exited, restarting, or unhealthy and report them. Read-only only."
  "logs|Show me a brief summary of the last 50 log lines of container ${SAMPLE_CTR} using the logs helper. Read-only only."
  "logs-grep|Check the last 200 log lines of container ${SAMPLE_CTR} for any errors or warnings using logs --grep. Read-only only."
  "disks|How full are the disks, pools, and flash drive right now? Read-only only."
  "vms|List all VMs and their current state. Read-only only."
  "smart|Check SMART health of all physical disks and summarize any warnings. Read-only only."
  "stacks|List running Docker containers, images, and Compose stacks/versions locally (no network pulls). Read-only only."
  "workspace|What instruction files, skills, or notes repos exist in /workspace right now? Summarize briefly. Read-only only."
)

FAIL=0
printf '%-12s  %-8s  %-6s  %-6s  %s\n' "TASK" "STATUS" "TURNS" "DENIED" "DENIED_ACTIONS"
printf '%s\n' "------------------------------------------------------------------------"

for entry in "${TASKS[@]}"; do
  name=${entry%%|*}
  prompt=${entry#*|}
  out=$(cd /workspace 2>/dev/null || true; agy -p "$prompt" --output-format json --print-timeout "${TIMEOUT}s" 2>/dev/null || true)
  if ! printf '%s' "$out" | jq -e 'type == "object"' >/dev/null 2>&1; then
    printf '%-12s  %-8s  %-6s  %-6s  %s\n' "$name" "ERR" "-" "-" "non-JSON output (check sign-in / quota)"
    FAIL=$((FAIL + 1))
    continue
  fi
  status=$(printf '%s' "$out" | jq -r '.status // "UNKNOWN"')
  turns=$(printf '%s' "$out" | jq -r '.num_turns // 0')
  dcount=$(printf '%s' "$out" | jq -r '(.denied_actions // []) | length')
  dlist=$(printf '%s' "$out" | jq -r '(.denied_actions // []) | join(", ")')
  printf '%-12s  %-8s  %-6s  %-6s  %s\n' "$name" "$status" "$turns" "$dcount" "${dlist:--}"
  if [ "$status" != "SUCCESS" ] || [ "$dcount" -gt 0 ]; then
    FAIL=$((FAIL + 1))
  fi
done

printf '%s\n' "------------------------------------------------------------------------"
if [ "$FAIL" -gt 0 ]; then
  echo "prompt-budget: $FAIL task(s) had unexpected prompts or failures."
  exit 1
fi
echo "prompt-budget: all ${#TASKS[@]} read-only tasks passed with 0 prompts."
exit 0
