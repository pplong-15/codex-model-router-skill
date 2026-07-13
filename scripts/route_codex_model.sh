#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCENE=""
TASK_TEXT=""
MODE="advisory"
SCOPE="next-run"
PROMPT=""
EXECUTE=false
PREFER_FAST=false
ALLOW_UNLISTED=false
CURRENT_MODEL=""
CURRENT_EFFORT=""
CURRENT_TIER=""
PROJECT_DIR="$PWD"

usage() {
  cat <<'USAGE'
Usage: route_codex_model.sh [options]

Options:
  --scene NAME             Explicit route scene.
  --task TEXT              Task text used for lightweight scene classification.
  --mode advisory|auto     Route mode. Default: advisory.
  --scope current|next-run Automation target. Default: next-run.
  --prompt TEXT            Prompt for a new automatic Codex run.
  --execute                Execute the new run. Otherwise output a dry-run plan.
  --prefer-fast            Request the fast service tier when supported.
  --allow-unlisted         Permit execution with a model absent from the live catalog.
  --current-model ID       Host-verified current model.
  --current-effort LEVEL   Host-verified current reasoning effort.
  --service-tier TIER      Host-verified current service tier.
  --project-dir PATH       Project used for config discovery.
  -h, --help               Show this help.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --scene) SCENE="${2:?missing scene}"; shift 2 ;;
    --task) TASK_TEXT="${2:?missing task}"; shift 2 ;;
    --mode) MODE="${2:?missing mode}"; shift 2 ;;
    --scope) SCOPE="${2:?missing scope}"; shift 2 ;;
    --prompt) PROMPT="${2:?missing prompt}"; shift 2 ;;
    --execute) EXECUTE=true; shift ;;
    --prefer-fast) PREFER_FAST=true; shift ;;
    --allow-unlisted) ALLOW_UNLISTED=true; shift ;;
    --current-model) CURRENT_MODEL="${2:?missing model}"; shift 2 ;;
    --current-effort) CURRENT_EFFORT="${2:?missing effort}"; shift 2 ;;
    --service-tier) CURRENT_TIER="${2:?missing tier}"; shift 2 ;;
    --project-dir) PROJECT_DIR="${2:?missing path}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[[ "$MODE" == "advisory" || "$MODE" == "auto" ]] || { echo "Invalid mode: $MODE" >&2; exit 2; }
[[ "$SCOPE" == "current" || "$SCOPE" == "next-run" ]] || { echo "Invalid scope: $SCOPE" >&2; exit 2; }

classify_scene() {
  local task="$1"
  case "$task" in
    *审计*|*验收*|*安全*|*review*|*audit*|*security*) printf review_verifier ;;
    *架构*|*系统设计*|*architecture*|*system\ design*) printf architecture_design ;;
    *重构*|*迁移*|*多文件*|*refactor*|*migration*|*multi-file*) printf multi_file_refactor ;;
    *调试*|*报错*|*错误*|*debug*|*failing*|*bug*) printf debugging ;;
    *OCR*|*ocr*|*识别*|*提取图片*|*scanned*) printf ocr_document_extraction ;;
    *网页*|*调研*|*搜索*|*research*|*web*) printf web_research ;;
    *批量*|*格式化*|*转换*|*batch*|*format*|*transform*) printf batch_formatting ;;
    *解释*|*状态*|*回答*|*explain*|*status*|*answer*) printf quick_answer ;;
    *) printf code_change ;;
  esac
}

if [[ -z "$SCENE" ]]; then
  SCENE="$(classify_scene "$TASK_TEXT")"
fi

case "$SCENE" in
  quick_answer|simple_edit|batch_formatting|ocr_document_extraction)
    TASK_LEVEL="S0"
    MODEL_CLASS="clear_repeatable"
    DESIRED_EFFORT="low"
    EFFORT_SPEED="fast"
    CANDIDATES='["gpt-5.6-luna","gpt-5.4-mini","gpt-5.3-codex-spark"]'
    ;;
  code_change|web_research)
    TASK_LEVEL="S1"
    MODEL_CLASS="everyday_workhorse"
    DESIRED_EFFORT="medium"
    EFFORT_SPEED="balanced"
    CANDIDATES='["gpt-5.6-terra","gpt-5.5","gpt-5.4","gpt-5.3-codex"]'
    ;;
  debugging|multi_file_refactor|architecture_design|long_context_handoff)
    TASK_LEVEL="S2"
    MODEL_CLASS="complex_frontier"
    DESIRED_EFFORT="high"
    EFFORT_SPEED="deep"
    CANDIDATES='["gpt-5.6-sol","gpt-5.5","gpt-5.4"]'
    ;;
  review_verifier|high_stakes_analysis)
    TASK_LEVEL="S3"
    MODEL_CLASS="strongest_confirmed"
    DESIRED_EFFORT="xhigh"
    EFFORT_SPEED="deepest"
    CANDIDATES='["gpt-5.6-sol","gpt-5.5","gpt-5.4"]'
    ;;
  *) echo "Unknown scene: $SCENE" >&2; exit 2 ;;
esac

PROBE_ARGS=(--project-dir "$PROJECT_DIR")
[[ -n "$CURRENT_MODEL" ]] && PROBE_ARGS+=(--current-model "$CURRENT_MODEL")
[[ -n "$CURRENT_EFFORT" ]] && PROBE_ARGS+=(--current-effort "$CURRENT_EFFORT")
[[ -n "$CURRENT_TIER" ]] && PROBE_ARGS+=(--service-tier "$CURRENT_TIER")
PROBE_JSON="$($SCRIPT_DIR/probe_codex_context.sh "${PROBE_ARGS[@]}")"

EFFECTIVE_MODEL="$(jq -r '.effective_context_for_routing.model // ""' <<<"$PROBE_JSON")"
EFFECTIVE_EFFORT="$(jq -r '.effective_context_for_routing.reasoning_effort // ""' <<<"$PROBE_JSON")"
TRUTH_LEVEL="$(jq -r '.effective_context_for_routing.truth_level' <<<"$PROBE_JSON")"
IDEAL_MODEL="$(jq -r '.[0]' <<<"$CANDIDATES")"

SELECTED_MODEL="$(jq -r \
  --arg current "$EFFECTIVE_MODEL" \
  --argjson candidates "$CANDIDATES" '
  .catalog.models as $models |
  if ($current != "" and any($candidates[]; . == $current)) then
    $current
  else
    ([ $candidates[] as $candidate |
       $models[] |
       select(.slug == $candidate and .visibility == "list") |
       .slug ] | first) //
    ([ $models[] | select(.visibility == "list") ] | sort_by(.priority) | first | .slug // "")
  end
' <<<"$PROBE_JSON")"

if [[ -z "$SELECTED_MODEL" ]]; then
  echo "No routable Codex model was found." >&2
  exit 4
fi

CATALOG_VISIBLE="$(jq -r --arg id "$SELECTED_MODEL" 'any(.catalog.models[]; .slug == $id and .visibility == "list")' <<<"$PROBE_JSON")"
if [[ "$CATALOG_VISIBLE" == true ]]; then
  AVAILABILITY="catalog_visible"
elif [[ "$SELECTED_MODEL" == "$EFFECTIVE_MODEL" && -n "$EFFECTIVE_MODEL" ]]; then
  AVAILABILITY="configured_unverified"
else
  AVAILABILITY="official_policy_only"
fi

EFFORT_SUPPORTED="$(jq -r --arg id "$SELECTED_MODEL" --arg effort "$DESIRED_EFFORT" '
  ([.catalog.models[] | select(.slug == $id)] | first) as $model |
  if $model == null then "unknown"
  elif any($model.supported_reasoning_levels[]; . == $effort) then "true"
  else "false"
  end
' <<<"$PROBE_JSON")"

if [[ "$EFFORT_SUPPORTED" == false ]]; then
  SELECTED_EFFORT="$(jq -r --arg id "$SELECTED_MODEL" '
    ([.catalog.models[] | select(.slug == $id)] | first) as $model |
    $model.default_reasoning_level // ($model.supported_reasoning_levels[0] // "medium")
  ' <<<"$PROBE_JSON")"
else
  SELECTED_EFFORT="$DESIRED_EFFORT"
fi

FAST_SUPPORTED="$(jq -r --arg id "$SELECTED_MODEL" '
  ([.catalog.models[] | select(.slug == $id)] | first) as $model |
  if $model == null then false
  else (any($model.additional_speed_tiers[]?; . == "fast") or any($model.service_tiers[]?; .id == "priority" or .id == "fast"))
  end
' <<<"$PROBE_JSON")"

if [[ "$PREFER_FAST" == true && "$FAST_SUPPORTED" == true ]]; then
  TARGET_SERVICE_TIER="fast"
else
  TARGET_SERVICE_TIER="default"
fi

if [[ "$TRUTH_LEVEL" != runtime_verified ]]; then
  MATCH_DECISION="advisory_due_unverified_runtime"
elif [[ "$EFFECTIVE_MODEL" == "$SELECTED_MODEL" && "$EFFECTIVE_EFFORT" == "$SELECTED_EFFORT" ]]; then
  MATCH_DECISION="continue_current_route"
elif [[ "$EFFECTIVE_MODEL" == "$SELECTED_MODEL" ]]; then
  MATCH_DECISION="change_reasoning_effort"
else
  MATCH_DECISION="change_model_and_effort"
fi

ACTION_STATUS="plan_only"
if [[ "$MODE" == auto && "$SCOPE" == current ]]; then
  ACTION_STATUS="HOST_CONTROL_REQUIRED"
elif [[ "$MODE" == auto && "$EXECUTE" == true ]]; then
  ACTION_STATUS="execute_next_run"
elif [[ "$MODE" == auto ]]; then
  ACTION_STATUS="auto_dry_run"
fi

LAUNCH_ARGV="$(jq -n \
  --arg model "$SELECTED_MODEL" \
  --arg effort "$SELECTED_EFFORT" \
  --arg tier "$TARGET_SERVICE_TIER" \
  --arg prompt "${PROMPT:-<PROMPT>}" '
  ["codex", "exec", "-m", $model, "-c", ("model_reasoning_effort=\"" + $effort + "\"")]
  + (if $tier == "fast" then ["-c", "service_tier=\"fast\""] else [] end)
  + [$prompt]
')"

DECISION_JSON="$(jq -n \
  --arg mode "$MODE" \
  --arg scope "$SCOPE" \
  --arg scene "$SCENE" \
  --arg level "$TASK_LEVEL" \
  --arg model_class "$MODEL_CLASS" \
  --arg ideal_model "$IDEAL_MODEL" \
  --arg selected_model "$SELECTED_MODEL" \
  --arg availability "$AVAILABILITY" \
  --arg desired_effort "$DESIRED_EFFORT" \
  --arg selected_effort "$SELECTED_EFFORT" \
  --arg effort_speed "$EFFORT_SPEED" \
  --arg effort_supported "$EFFORT_SUPPORTED" \
  --arg service_tier "$TARGET_SERVICE_TIER" \
  --arg match_decision "$MATCH_DECISION" \
  --arg action_status "$ACTION_STATUS" \
  --argjson execute "$EXECUTE" \
  --argjson prefer_fast "$PREFER_FAST" \
  --argjson candidates "$CANDIDATES" \
  --argjson launch_argv "$LAUNCH_ARGV" \
  --argjson probe "$PROBE_JSON" '
  {
    status: "route_ready",
    task: {
      scene: $scene,
      level: $level,
      model_class: $model_class
    },
    detected_context: $probe.effective_context_for_routing,
    recommendation: {
      policy_ideal_model: $ideal_model,
      candidate_order: $candidates,
      executable_model: $selected_model,
      availability: $availability,
      desired_reasoning_effort: $desired_effort,
      executable_reasoning_effort: $selected_effort,
      reasoning_speed_label: $effort_speed,
      effort_catalog_support: $effort_supported,
      service_tier: $service_tier,
      fast_service_requested: $prefer_fast
    },
    match_result: {
      decision: $match_decision,
      runtime_context_verified: ($probe.runtime_context.verified)
    },
    action: {
      mode: $mode,
      scope: $scope,
      status: $action_status,
      execute: $execute,
      launch_argv: $launch_argv,
      current_session_instruction: (if $scope == "current" then "Use /model or the host model switcher, then re-probe session metadata." else null end),
      future_default_patch: ("model = \"" + $selected_model + "\"\nmodel_reasoning_effort = \"" + $selected_effort + "\"" + (if $service_tier == "fast" then "\nservice_tier = \"fast\"" else "" end))
    },
    did_not_prove: ($probe.did_not_prove + [
      "The policy ideal model may be absent from this account catalog.",
      "A dry-run route is not proof that the selected model launched.",
      "A next-run launch does not hot-switch the current session."
    ]),
    redline_check: {
      secrets_read: false,
      user_config_modified: false,
      current_session_hot_switch_claimed: false,
      quota_consuming_run_started: ($mode == "auto" and $execute and $scope == "next-run")
    }
  }')"

if [[ "$MODE" == auto && "$SCOPE" == current && "$EXECUTE" == true ]]; then
  printf '%s\n' "$DECISION_JSON"
  exit 3
fi

if [[ "$MODE" == auto && "$EXECUTE" == true ]]; then
  [[ -n "$PROMPT" ]] || { echo "--prompt is required with --execute" >&2; exit 2; }
  if [[ "$CATALOG_VISIBLE" != true && "$ALLOW_UNLISTED" != true ]]; then
    echo "Refusing unlisted model execution: $SELECTED_MODEL. Use --allow-unlisted only after explicit review." >&2
    exit 5
  fi
  printf '%s\n' "$DECISION_JSON" >&2
  COMMAND=(codex exec -m "$SELECTED_MODEL" -c "model_reasoning_effort=\"$SELECTED_EFFORT\"")
  [[ "$TARGET_SERVICE_TIER" == fast ]] && COMMAND+=(-c 'service_tier="fast"')
  exec "${COMMAND[@]}" "$PROMPT"
fi

printf '%s\n' "$DECISION_JSON"
