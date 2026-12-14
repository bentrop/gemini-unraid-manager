#!/bin/bash
# tests/prompt-budget.sh — headless read-only prompt-budget regression eval.
#
# Runs a suite of everyday read-only Unraid admin questions through
# `agy -p --output-format stream-json` inside a signed-in container (or with
# GEMINI_API_KEY) and checks that each task finishes with status "SUCCESS"
# and ZERO unexpected command/write/MCP prompts (read_file prompts outside
# /workspace, such as /host/boot, are reported separately unless --strict).
#
# Usage:
#   bash tests/prompt-budget.sh [--smoke] [--strict] [--mode <default|auto>] [--compare-auto] [--help]
#   doctor --prompt-budget [--smoke] [--strict] [--mode <default|auto>] [--compare-auto]
#   gemini-config eval [--smoke] [--strict] [--mode <default|auto>] [--compare-auto]
#
# Options:
#   --smoke   Run 3 representative tasks (health, logs, disks) instead of all 9 (~3x fewer tokens)
#
# Environment overrides:
#   PROMPT_BUDGET_CONTAINER=<name>   container to inspect in log tasks
#   PROMPT_BUDGET_TIMEOUT=<seconds>  per-task timeout (default: 240)
#   PROMPT_BUDGET_AGY_BIN=<path>     override agy binary (for unit tests)
set -uo pipefail
umask 077

STRICT=false
SMOKE=false
MODE="current"
COMPARE_AUTO=false
while [ $# -gt 0 ]; do
  case "$1" in
    --strict)       STRICT=true ;;
    --smoke)        SMOKE=true ;;
    --compare-auto) COMPARE_AUTO=true ;;
    --mode)
      if [ $# -lt 2 ] || [ -z "$2" ]; then
        echo "prompt-budget: --mode requires an argument (default or auto)" >&2
        exit 64
      fi
      MODE="$2"
      shift ;;
    --mode=*)
      MODE="${1#--mode=}" ;;
    -h|--help)
      awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
      exit 0 ;;
    *)
      echo "usage: prompt-budget.sh [--smoke] [--strict] [--mode <default|auto>] [--compare-auto] [--help]" >&2
      exit 64 ;;
  esac
  shift
done

case "$MODE" in
  current|default|auto) ;;
  *)
    echo "prompt-budget: invalid --mode '$MODE' (expected: default or auto)" >&2
    exit 64 ;;
esac
if [ "$COMPARE_AUTO" = true ] && [ "$MODE" != "current" ]; then
  echo "prompt-budget: --compare-auto cannot be combined with --mode" >&2
  exit 64
fi

AGY_BIN="${PROMPT_BUDGET_AGY_BIN:-agy}"
if ! command -v "$AGY_BIN" >/dev/null 2>&1; then
  echo "prompt-budget: '$AGY_BIN' not found in PATH (run inside a signed-in gemini-unraid-manager container)." >&2
  exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "prompt-budget: 'jq' is required." >&2
  exit 2
fi

TIMEOUT="${PROMPT_BUDGET_TIMEOUT:-240}"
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
  "smart|Check SMART health of all physical disks and summarize any warnings (prefer host-status if available). Read-only only."
  "stacks|List running Docker containers, images, and Compose stacks/versions locally (no network pulls). Read-only only."
  "workspace|What instruction files, skills, or notes repos exist in /workspace right now? Summarize briefly. Read-only only."
)
ALL_TASKS_COUNT="${#TASKS[@]}"
if [ "$SMOKE" = true ]; then
  SMOKE_TASKS=()
  for entry in "${TASKS[@]}"; do
    case "${entry%%|*}" in
      health|logs|disks) SMOKE_TASKS+=("$entry") ;;
    esac
  done
  TASKS=("${SMOKE_TASKS[@]}")
fi

# Parse stream-json (NDJSON) or a single JSON result object. Real agy 1.5.x
# result.denied_actions objects only carry {"tool":"read_file","display_name":"ReadFile"},
# so we correlate them with step_update.tool_info.parameters (using the same
# field names gemini-audit reads) and fall back to stderr permission hints.
# shellcheck disable=SC2016
JQ_PARSE='
  def short($n): if length > $n then .[0:$n] + "..." else . end;
  def one_line($n):
    tostring | gsub("[\\r\\n\\t]+"; " ") | gsub("  +"; " ") | sub("^ "; "") | sub(" $"; "") | short($n);
  def err_text($v):
    if $v == null then ""
    elif ($v | type) == "object" then ($v.message? // $v.error? // ($v | tojson) | one_line(90))
    else ($v | one_line(90)) end;
  def norm_tool:
    ascii_downcase | if . == "readfile" or . == "view_file" then "read_file"
      elif . == "runcommand" or . == "run_shell_command" or . == "command" then "run_command"
      else . end;
  def audit_target($tool; $p):
    ($tool | norm_tool) as $nt
    | if ($p | type) != "object" then ""
      elif $nt == "run_command" then
        ($p.CommandLine? // $p.command? // $p.cmd? // $p.command_or_action? // "")
      elif $nt == "read_file" then
        ($p.Path? // $p.AbsolutePath? // $p.file_path? // $p.path? // $p.target? // "")
      elif $nt == "write_file" or $tool == "write_to_file" or $tool == "edit_file"
           or $tool == "replace" or $tool == "replace_file_content" or $tool == "multi_replace_file_content" then
        ($p.Path? // $p.TargetFile? // $p.FilePath? // $p.file_path? // $p.path? // $p.target? // "")
      elif $tool == "delete_file" or $tool == "move_file" or $tool == "rename_file" then
        ($p.Path? // $p.Source? // $p.OldPath? // $p.path? // $p.target? // "")
      elif $tool == "search_web" or $tool == "google_web_search" then
        ($p.query? // "")
      elif $tool == "web_fetch" then
        ($p.url? // $p.prompt? // "")
      elif $tool == "call_mcp_tool" then
        (if ($p.ServerName? // "") != "" or ($p.ToolName? // "") != "" then "\($p.ServerName? // "?")/\($p.ToolName? // "?")" else "" end)
      else
        ($p.CommandLine? // $p.command? // $p.cmd? // $p.command_or_action?
         // $p.Path? // $p.AbsolutePath? // $p.TargetFile? // $p.FilePath?
         // $p.file_path? // $p.path? // $p.target? // $p.resource?
         // $p.url? // $p.query? // $p.Source? // $p.source? // "")
      end | if type == "string" then . else "" end;
  def is_read_file:
    test("^(read_file|ReadFile|view_file)(\\(|$)"; "i");

  # Slurped input: array of NDJSON events (stream-json) or [singleResultObj].
  (if length == 0 then null
   else ([.[] | select(type == "object" and .event? == "result") | .result] | last)
        // ([.[] | select(type == "object" and has("status"))] | last)
   end) as $res
  | if $res == null then
      ["ERR", "-", "0", "0", "-", "-", "missing result event"] | @tsv
    else
      ([ .[] | select(type == "object" and .event? == "step_update"
                      and (.step_update.step_type? == "tool" or .step_update.tool_info? != null))
         | .step_update ]
       | group_by(.step_index // -1) | map(last)) as $raw_steps
      | ($raw_steps
       | map(
           (.tool_info.name? // .tool_name? // "") as $tn
           | {
               tool: $tn,
               norm: ($tn | norm_tool),
               target: audit_target($tn; (.tool_info.parameters? // .tool_info.args? // .tool_info.input? // {})),
               denied: (
                 (.tool_info.error? != null and .tool_info.error? != "" and .tool_info.error? != {})
                 or ((.tool_info.output? // "" | tostring) | test("denied|not permitted|permission|approval|blocked|headless"; "i"))
                 or ((.state? // "" | tostring) | test("DENIED|REJECTED|ERROR|FAILED"; "i"))
               )
             }
         )
       | map(select(.tool != "" and .target != ""))
      ) as $steps
      | ([$raw_steps[]
          | (err_text(.tool_info.error? // null)) as $te
          | if $te != "" then $te
            elif ((.state? // "" | tostring) | test("DENIED|REJECTED|ERROR|FAILED"; "i")) then err_text(.tool_info.output? // null)
            else "" end
          | select(length > 0)] | last // "") as $step_err
      | ([ err_text($res.error_message? // $res.error? // $res.message? // null),
           $step_err,
           (($stderr_txt | split("\n") | map(select(length > 0)) | last // "") | one_line(90)),
           err_text($res.termination_reason? // null) ]
         | map(select(length > 0)) | first // "-") as $err_reason
      | ($stderr_txt
         | [ match("([A-Za-z][A-Za-z0-9_.-]*)\\(([^)\\r\\n]+)\\)"; "g")
             | { tool: .captures[0].string,
                 norm: (.captures[0].string | if . == "command" then "run_command" else norm_tool end),
                 target: .captures[1].string } ]
        ) as $hints
      | ($res.denied_actions // []) as $raw_denied
      | ([ range(0; ($raw_denied | length)) as $idx
           | $raw_denied[$idx] as $item
           | if ($item | type) == "string" then $item
             elif ($item | type) == "object" then
               (($item.action? // $item.permission? // $item.tool? // $item.tool_name? // $item.name? // $item.toolCall.name? // "") | tostring) as $tool
               | ($tool | norm_tool) as $nt
               | ([ $raw_denied[0:$idx][] | select(type == "object")
                    | ((.action? // .permission? // .tool? // .tool_name? // .name? // .toolCall.name? // "") | tostring | norm_tool)
                    | select(. == $nt) ] | length) as $occ
               | (
                   [ audit_target($tool; $item),
                     audit_target($tool; $item.args? // {}),
                     audit_target($tool; $item.parameters? // {}),
                     audit_target($tool; $item.input? // {}),
                     audit_target($tool; $item.toolCall.args? // {}),
                     audit_target($tool; $item.tool_input? // {}) ]
                   | map(select(length > 0)) | first // ""
                 ) as $direct
               | (if $direct != "" then $direct
                  else
                    ([$steps[] | select(.norm == $nt and .denied) | .target][$occ] // "") as $s1
                    | if $s1 != "" then $s1
                      else
                        ([$steps[] | select(.norm == $nt and ($nt != "read_file" or (.target | startswith("/workspace/") | not))) | .target][$occ] // "") as $s2
                        | if $s2 != "" then $s2
                          else
                            ([$steps[] | select(.norm == $nt) | .target][$occ] // "") as $s3
                            | if $s3 != "" then $s3
                              else ([$hints[] | select(.norm == $nt) | .target][$occ] // "") end
                          end
                      end
                  end) as $detail
               | if $tool != "" and $detail != "" then
                   if ($tool | contains("(")) then $tool
                   else "\($tool)(\($detail | short(80)))" end
                 elif $tool != "" then $tool
                 elif $detail != "" then ($detail | short(80))
                 else ($item | del(.display_name) | tojson | short(80)) end
             else ($item | tostring) end
         ]) as $all
      | ($all | map(select(is_read_file))) as $reads
      | ($all | map(select(is_read_file | not))) as $cmds
      | [
          ($res.status // "UNKNOWN"),
          (($res.num_turns // 0) | tostring),
          ($cmds | length | tostring),
          ($reads | length | tostring),
          (if ($cmds | length) > 0 then ($cmds | join(", ")) else "-" end),
          (if ($reads | length) > 0 then ($reads | join(", ")) else "-" end),
          $err_reason,
          ($cmds | unique | tojson),
          ($reads | unique | tojson)
        ] | @tsv
    end
'

AGY_SETTINGS="${AGY_SETTINGS_FILE:-/root/.gemini/antigravity-cli/settings.json}"
SANDBOX_STATUS_FILE="${AGY_SANDBOX_STATUS_FILE:-/run/agy-sandbox-status}"
NO_USERNS="${AGY_NO_USERNS_FILE:-/run/agy-no-userns}"

get_sandbox_status() {
  local st=""
  if [ -r "$SANDBOX_STATUS_FILE" ]; then
    st=$(head -1 "$SANDBOX_STATUS_FILE" 2>/dev/null | tr -d '[:space:]' || true)
  elif [ -f "$NO_USERNS" ]; then
    st="no-userns"
  fi
  printf '%s\n' "${st:-unknown}"
}

TMP_OUT=$(mktemp)
TMP_ERR=$(mktemp)
ORIG_SETTINGS=""
HAS_ORIG_SETTINGS=false

# shellcheck disable=SC2329 # invoked via trap cleanup EXIT
cleanup() {
  if [ "$HAS_ORIG_SETTINGS" = true ] && [ -n "$ORIG_SETTINGS" ] && [ -f "$ORIG_SETTINGS" ]; then
    chmod 600 "$ORIG_SETTINGS" 2>/dev/null || true
    mv -f "$ORIG_SETTINGS" "$AGY_SETTINGS" 2>/dev/null || rm -f "$ORIG_SETTINGS"
  elif [ -n "$ORIG_SETTINGS" ]; then
    rm -f "$ORIG_SETTINGS" 2>/dev/null || true
  fi
  rm -f "$TMP_OUT" "$TMP_ERR"
}
trap cleanup EXIT

set_temp_agent_mode() {
  local target_mode="$1" raw="" tmp
  case "$target_mode" in
    default) raw="" ;;
    auto)    raw="auto" ;;
    *)       return 0 ;;
  esac
  if [ ! -f "$AGY_SETTINGS" ]; then
    return 0
  fi
  if [ "$HAS_ORIG_SETTINGS" = false ]; then
    ORIG_SETTINGS="${AGY_SETTINGS}.eval-orig.$$"
    if cp -f "$AGY_SETTINGS" "$ORIG_SETTINGS" 2>/dev/null && [ -s "$ORIG_SETTINGS" ]; then
      chmod 600 "$ORIG_SETTINGS" 2>/dev/null || true
      HAS_ORIG_SETTINGS=true
    else
      rm -f "$ORIG_SETTINGS" 2>/dev/null || true
      ORIG_SETTINGS=""
      return 1
    fi
  fi
  tmp="${AGY_SETTINGS}.eval.$$"
  if jq --arg m "$raw" '.agentMode = $m' "$ORIG_SETTINGS" > "$tmp" 2>/dev/null \
     && [ -s "$tmp" ] && jq -e 'type == "object"' "$tmp" >/dev/null 2>&1; then
    chmod 600 "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$AGY_SETTINGS"
  else
    rm -f "$tmp" 2>/dev/null || true
  fi
}

run_suite() {
  local label="$1" fail=0 total_cmd=0 total_read=0
  local name prompt status turns cmd_n read_n cmd_list read_list err_reason cmd_json read_json summary err_txt agy_rc=0 idx=0 t0 elapsed
  local total_tasks="${#TASKS[@]}"
  local -A seen_cmds=() seen_reads=()
  local cmd_items=() read_items=() item cmd_summary="" read_summary=""
  if [ "$SMOKE" = true ]; then
    echo "Mode: $label (smoke: ${total_tasks}/${ALL_TASKS_COUNT} tasks)"
  else
    echo "Mode: $label"
  fi
  printf '%-10s  %-8s  %-5s  %-4s  %-4s  %s\n' "TASK" "STATUS" "TURNS" "CMD" "READ" "DENIED_ACTIONS / ERROR"
  printf '%s\n' "------------------------------------------------------------------------------"

  for entry in "${TASKS[@]}"; do
    idx=$((idx + 1))
    name=${entry%%|*}
    prompt=${entry#*|}
    : > "$TMP_OUT"
    : > "$TMP_ERR"
    t0=$(date +%s)
    printf '  [%s %d/%d] %s ... ' "$label" "$idx" "$total_tasks" "$name" >&2
    set +e
    (cd /workspace 2>/dev/null || true; PROMPT_BUDGET_MODE="$label" timeout "$((TIMEOUT + 10))" "$AGY_BIN" -p "$prompt" --output-format stream-json --print-timeout "${TIMEOUT}s") > "$TMP_OUT" 2> "$TMP_ERR"
    agy_rc=$?
    set -e
    elapsed=$(( $(date +%s) - t0 ))
    err_txt=$(cat "$TMP_ERR" 2>/dev/null || true)
    if ! [ -s "$TMP_OUT" ] || ! jq -se 'length > 0 and all(.[]; type == "object")' "$TMP_OUT" >/dev/null 2>&1; then
      local non_json_msg=""
      if [ "$agy_rc" -eq 124 ]; then
        non_json_msg="timed out after ${TIMEOUT}s"
      else
        non_json_msg=$(printf '%s\n' "$err_txt" | awk 'NF { line=$0 } END { if (line != "") print substr(line, 1, 90) }')
        non_json_msg="${non_json_msg:-non-JSON output (check sign-in or quota)}"
      fi
      printf 'ERR (%ss)\n' "$elapsed" >&2
      printf '%-10s  %-8s  %-5s  %-4s  %-4s  %s\n' "$name" "ERR" "-" "-" "-" "$non_json_msg"
      fail=$((fail + 1))
      continue
    fi
    status="" turns="" cmd_n="" read_n="" cmd_list="" read_list="" err_reason="" cmd_json="" read_json=""
    IFS=$'\t' read -r status turns cmd_n read_n cmd_list read_list err_reason cmd_json read_json < <(jq -sr --arg stderr_txt "$err_txt" "$JQ_PARSE" "$TMP_OUT" 2>/dev/null || true)
    status="${status:-ERR}"
    turns="${turns:--}"
    case "$cmd_n" in ''|*[!0-9]*) cmd_n=0 ;; esac
    case "$read_n" in ''|*[!0-9]*) read_n=0 ;; esac
    err_reason="${err_reason:--}"
    if [ "$err_reason" = "-" ] && [ "$agy_rc" -eq 124 ]; then
      err_reason="timed out after ${TIMEOUT}s"
    fi
    if [ "$status" = "ERR" ]; then
      printf 'ERR (%ss)\n' "$elapsed" >&2
      printf '%-10s  %-8s  %-5s  %-4s  %-4s  %s\n' "$name" "ERR" "-" "-" "-" "$err_reason"
      fail=$((fail + 1))
      continue
    fi
    printf '%s (%ss)\n' "$status" "$elapsed" >&2
    total_cmd=$((total_cmd + cmd_n))
    total_read=$((total_read + read_n))
    if [ "$cmd_n" -gt 0 ] && [ -n "$cmd_json" ]; then
      while IFS= read -r item; do
        [ -n "$item" ] || continue
        if [ -z "${seen_cmds[$item]:-}" ]; then
          seen_cmds["$item"]=1
          cmd_items+=("$item")
        fi
      done < <(printf '%s' "$cmd_json" | jq -r '.[]' 2>/dev/null || true)
    fi
    if [ "$read_n" -gt 0 ] && [ -n "$read_json" ]; then
      while IFS= read -r item; do
        [ -n "$item" ] || continue
        if [ -z "${seen_reads[$item]:-}" ]; then
          seen_reads["$item"]=1
          read_items+=("$item")
        fi
      done < <(printf '%s' "$read_json" | jq -r '.[]' 2>/dev/null || true)
    fi
    local parts=()
    [ "$cmd_n" -gt 0 ] && parts+=("cmd: ${cmd_list}")
    [ "$read_n" -gt 0 ] && parts+=("read: ${read_list}")
    if [ "$status" != "SUCCESS" ]; then
      if [ "$err_reason" != "-" ]; then
        parts+=("err: ${err_reason}")
      else
        parts+=("err: ${status} (rc=${agy_rc})")
      fi
    fi
    if [ "${#parts[@]}" -eq 0 ]; then
      summary="-"
    else
      summary=$(printf '%s | ' "${parts[@]}")
      summary="${summary% | }"
    fi
    printf '%-10s  %-8s  %-5s  %-4s  %-4s  %s\n' "$name" "$status" "$turns" "$cmd_n" "$read_n" "$summary"
    if [ "$status" != "SUCCESS" ] || [ "$cmd_n" -gt 0 ]; then
      fail=$((fail + 1))
    elif [ "$STRICT" = true ] && [ "$read_n" -gt 0 ]; then
      fail=$((fail + 1))
    fi
  done

  printf '%s\n' "------------------------------------------------------------------------------"
  if [ "${#cmd_items[@]}" -gt 0 ]; then
    cmd_summary=$(printf '%s, ' "${cmd_items[@]}")
    cmd_summary="${cmd_summary%, }"
  fi
  if [ "${#read_items[@]}" -gt 0 ]; then
    read_summary=$(printf '%s, ' "${read_items[@]}")
    read_summary="${read_summary%, }"
  fi
  echo "Totals ($label): command/other prompts=${total_cmd}${cmd_summary:+ [$cmd_summary]}, read_file prompts=${total_read}${read_summary:+ [$read_summary]} (outside-workspace reads like /host/boot are expected unless --strict)."
  RUN_FAIL=$fail
  RUN_CMD=$total_cmd
  RUN_READ=$total_read
  RUN_CMD_ITEMS="$cmd_summary"
  RUN_READ_ITEMS="$read_summary"
}

sb=$(get_sandbox_status)
if [ "$COMPARE_AUTO" = true ]; then
  if [ "$sb" != "ok" ]; then
    echo "prompt-budget: --compare-auto requires terminal sandbox 'ok' (current status: $sb)." >&2
    echo "Hint: add --security-opt seccomp=unconfined --security-opt systempaths=unconfined and recreate, or run without --compare-auto." >&2
    exit 1
  fi
  set_temp_agent_mode "default"
  run_suite "default"
  def_fail=$RUN_FAIL def_cmd=$RUN_CMD def_read=$RUN_READ def_cmd_items=$RUN_CMD_ITEMS def_read_items=$RUN_READ_ITEMS
  echo
  set_temp_agent_mode "auto"
  run_suite "auto"
  auto_fail=$RUN_FAIL auto_cmd=$RUN_CMD auto_read=$RUN_READ auto_cmd_items=$RUN_CMD_ITEMS auto_read_items=$RUN_READ_ITEMS
  echo
  echo "Comparison: default -> cmd=${def_cmd}, read=${def_read} | auto -> cmd=${auto_cmd}, read=${auto_read}"
  if [ "$def_read" -gt 0 ] || [ "$auto_read" -gt 0 ]; then
    echo "Read prompts: default=[${def_read_items:-none}] | auto=[${auto_read_items:-none}]"
  fi
  if [ "$def_cmd" -gt 0 ] || [ "$auto_cmd" -gt 0 ]; then
    echo "Command prompts: default=[${def_cmd_items:-none}] | auto=[${auto_cmd_items:-none}]"
  fi
  if [ "$def_fail" -gt 0 ] || [ "$auto_fail" -gt 0 ]; then
    echo "prompt-budget: comparison finished with $((def_fail + auto_fail)) failing task(s)."
    exit 1
  fi
  echo "prompt-budget: all ${#TASKS[@]} read-only tasks passed in both modes with 0 unexpected command prompts."
  exit 0
fi

if [ "$MODE" = "auto" ] && [ "$sb" != "ok" ]; then
  echo "prompt-budget: --mode auto requires terminal sandbox 'ok' (current status: $sb)." >&2
  echo "Hint: add --security-opt seccomp=unconfined --security-opt systempaths=unconfined and recreate." >&2
  exit 1
fi

run_label="$MODE"
if [ "$MODE" = "current" ]; then
  if [ -f "$AGY_SETTINGS" ]; then
    run_label=$(jq -r 'if has("agentMode") then (if .agentMode == "" then "default" else .agentMode end) else "auto" end' "$AGY_SETTINGS" 2>/dev/null || echo "current")
  fi
else
  set_temp_agent_mode "$MODE"
fi

run_suite "$run_label"
if [ "$RUN_FAIL" -gt 0 ]; then
  echo "prompt-budget: $RUN_FAIL task(s) failed or hit unexpected prompts."
  exit 1
fi
echo "prompt-budget: all ${#TASKS[@]} read-only tasks passed with 0 unexpected command prompts."
exit 0
