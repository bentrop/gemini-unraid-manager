#!/bin/bash
# tests/prompt-budget.sh — headless read-only prompt-budget regression eval.
#
# Runs a suite of everyday read-only Unraid admin questions through
# `agy -p --output-format json` inside a signed-in container (or with
# GEMINI_API_KEY) and checks that each task finishes with status "SUCCESS"
# and ZERO unexpected command/write/MCP prompts (read_file prompts outside
# /workspace, such as /host/boot, are reported separately unless --strict).
#
# Usage:
#   bash tests/prompt-budget.sh [--strict] [--help]
#   doctor --prompt-budget [--strict]
#   gemini-config eval [--strict]
#
# Environment overrides:
#   PROMPT_BUDGET_CONTAINER=<name>   container to inspect in log tasks
#   PROMPT_BUDGET_TIMEOUT=<seconds>  per-task timeout (default: 120)
#   PROMPT_BUDGET_AGY_BIN=<path>     override agy binary (for unit tests)
set -uo pipefail

STRICT=false
for arg in "$@"; do
  case "$arg" in
    --strict) STRICT=true ;;
    -h|--help)
      awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
      exit 0 ;;
    *)
      echo "usage: prompt-budget.sh [--strict] [--help]" >&2
      exit 64 ;;
  esac
done

AGY_BIN="${PROMPT_BUDGET_AGY_BIN:-agy}"
if ! command -v "$AGY_BIN" >/dev/null 2>&1; then
  echo "prompt-budget: '$AGY_BIN' not found in PATH (run inside a signed-in gemini-unraid-manager container)." >&2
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

# Normalize each denied_actions entry (string or object) into a compact label
# that includes the exact path or command so users know what to allow or ignore.
# shellcheck disable=SC2016
JQ_PARSE='
  def short($n): if length > $n then .[0:$n] + "..." else . end;
  def pick_str($o):
    if ($o | type) != "object" then ""
    else
      (
        $o.CommandLine? // $o.command? // $o.cmd?
        // $o.Path? // $o.AbsolutePath? // $o.TargetFile? // $o.FilePath?
        // $o.file_path? // $o.path? // $o.target? // $o.resource?
        // $o.url? // $o.query? // $o.Source? // $o.source?
        // ""
      ) | if type == "string" then . else "" end
    end;
  def fmt_action:
    if type == "string" then .
    elif type == "object" then
      ((.action? // .permission? // .tool? // .tool_name? // .name? // .toolCall.name? // "") | tostring) as $tool
      | (
          [ pick_str(.), pick_str(.args? // {}), pick_str(.input? // {}),
            pick_str(.parameters? // {}), pick_str(.toolCall.args? // {}),
            pick_str(.tool_input? // {}) ]
          | map(select(length > 0)) | first // ""
        ) as $detail
      | (if $tool != "" and $detail != "" then
           if ($tool | contains("(")) then $tool
           else "\($tool)(\($detail | short(80)))" end
         elif $tool != "" then
           (del(.tool, .tool_name, .name, .action, .id, .call_id, .toolCallId, .status)
            | with_entries(select(.value != null and .value != "" and .value != {} and .value != []))) as $rest
           | if ($rest | length) > 0 and (($tool | contains("(")) | not) then
               "\($tool)(\($rest | tojson | short(80)))"
             else $tool end
         elif $detail != "" then ($detail | short(80))
         else (tojson | short(80)) end)
    else tostring end;
  def is_read_file:
    test("^(read_file|ReadFile|view_file)(\\(|$)"; "i");

  (.denied_actions // [] | map(fmt_action)) as $all
  | ($all | map(select(is_read_file))) as $reads
  | ($all | map(select(is_read_file | not))) as $cmds
  | [
      (.status // "UNKNOWN"),
      ((.num_turns // 0) | tostring),
      ($cmds | length | tostring),
      ($reads | length | tostring),
      (if ($cmds | length) > 0 then ($cmds | join(", ")) else "-" end),
      (if ($reads | length) > 0 then ($reads | join(", ")) else "-" end)
    ] | @tsv
'

FAIL=0
TOTAL_CMD=0
TOTAL_READ=0
printf '%-10s  %-8s  %-5s  %-4s  %-4s  %s\n' "TASK" "STATUS" "TURNS" "CMD" "READ" "DENIED_ACTIONS"
printf '%s\n' "------------------------------------------------------------------------------"

for entry in "${TASKS[@]}"; do
  name=${entry%%|*}
  prompt=${entry#*|}
  out=$(cd /workspace 2>/dev/null || true; "$AGY_BIN" -p "$prompt" --output-format json --print-timeout "${TIMEOUT}s" 2>/dev/null || true)
  if ! printf '%s' "$out" | jq -e 'type == "object"' >/dev/null 2>&1; then
    printf '%-10s  %-8s  %-5s  %-4s  %-4s  %s\n' "$name" "ERR" "-" "-" "-" "non-JSON output (check sign-in or quota)"
    FAIL=$((FAIL + 1))
    continue
  fi
  IFS=$'\t' read -r status turns cmd_n read_n cmd_list read_list < <(printf '%s' "$out" | jq -r "$JQ_PARSE")
  TOTAL_CMD=$((TOTAL_CMD + cmd_n))
  TOTAL_READ=$((TOTAL_READ + read_n))
  summary="-"
  if [ "$cmd_n" -gt 0 ] && [ "$read_n" -gt 0 ]; then
    summary="cmd: ${cmd_list} | read: ${read_list}"
  elif [ "$cmd_n" -gt 0 ]; then
    summary="cmd: ${cmd_list}"
  elif [ "$read_n" -gt 0 ]; then
    summary="read: ${read_list}"
  fi
  printf '%-10s  %-8s  %-5s  %-4s  %-4s  %s\n' "$name" "$status" "$turns" "$cmd_n" "$read_n" "$summary"
  if [ "$status" != "SUCCESS" ] || [ "$cmd_n" -gt 0 ]; then
    FAIL=$((FAIL + 1))
  elif [ "$STRICT" = true ] && [ "$read_n" -gt 0 ]; then
    FAIL=$((FAIL + 1))
  fi
done

printf '%s\n' "------------------------------------------------------------------------------"
echo "Totals: command/other prompts=${TOTAL_CMD}, read_file prompts=${TOTAL_READ} (outside-workspace reads like /host/boot are expected unless --strict)."
if [ "$FAIL" -gt 0 ]; then
  echo "prompt-budget: $FAIL task(s) failed or hit unexpected prompts."
  exit 1
fi
echo "prompt-budget: all ${#TASKS[@]} read-only tasks passed with 0 unexpected command prompts."
exit 0
