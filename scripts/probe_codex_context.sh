#!/usr/bin/env bash
set -euo pipefail

CURRENT_MODEL="${CODEX_CURRENT_MODEL:-}"
CURRENT_EFFORT="${CODEX_CURRENT_REASONING_EFFORT:-}"
CURRENT_SERVICE_TIER="${CODEX_CURRENT_SERVICE_TIER:-}"
PROJECT_DIR="${PWD}"
USER_CONFIG="${CODEX_HOME:-$HOME/.codex}/config.toml"

usage() {
  cat <<'USAGE'
Usage: probe_codex_context.sh [options]

Options:
  --current-model ID       Host-verified model for the current session.
  --current-effort LEVEL   Host-verified reasoning effort for the current session.
  --service-tier TIER      Host-verified service tier for the current session.
  --project-dir PATH       Project whose .codex/config.toml should be inspected.
  --config PATH            User-level Codex config path.
  -h, --help               Show this help.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --current-model) CURRENT_MODEL="${2:?missing model}"; shift 2 ;;
    --current-effort) CURRENT_EFFORT="${2:?missing effort}"; shift 2 ;;
    --service-tier) CURRENT_SERVICE_TIER="${2:?missing tier}"; shift 2 ;;
    --project-dir) PROJECT_DIR="${2:?missing path}"; shift 2 ;;
    --config) USER_CONFIG="${2:?missing path}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

for dependency in codex jq awk; do
  if ! command -v "$dependency" >/dev/null 2>&1; then
    echo "Missing dependency: $dependency" >&2
    exit 127
  fi
done

read_toml_value() {
  local file="$1"
  local section="$2"
  local key="$3"
  [[ -f "$file" ]] || return 0
  awk -v wanted_section="$section" -v wanted_key="$key" '
    function trim(value) {
      sub(/^[[:space:]]+/, "", value)
      sub(/[[:space:]]+$/, "", value)
      return value
    }
    BEGIN { current_section = "" }
    /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
      current_section = $0
      gsub(/^[[:space:]]*\[|\][[:space:]]*$/, "", current_section)
      next
    }
    current_section == wanted_section {
      line = $0
      if (line ~ "^[[:space:]]*" wanted_key "[[:space:]]*=") {
        sub(/^[^=]*=[[:space:]]*/, "", line)
        sub(/[[:space:]]+#.*$/, "", line)
        line = trim(line)
        if (line ~ /^\".*\"$/) {
          sub(/^\"/, "", line)
          sub(/\"$/, "", line)
        }
        print line
        exit
      }
    }
  ' "$file"
}

PROJECT_CONFIG="$PROJECT_DIR/.codex/config.toml"
USER_MODEL="$(read_toml_value "$USER_CONFIG" "" model)"
USER_EFFORT="$(read_toml_value "$USER_CONFIG" "" model_reasoning_effort)"
USER_TIER="$(read_toml_value "$USER_CONFIG" "" service_tier)"
PROJECT_MODEL="$(read_toml_value "$PROJECT_CONFIG" "" model)"
PROJECT_EFFORT="$(read_toml_value "$PROJECT_CONFIG" "" model_reasoning_effort)"
PROJECT_TIER="$(read_toml_value "$PROJECT_CONFIG" "" service_tier)"
MANAGED_MODEL="$(read_toml_value "$USER_CONFIG" "models.new_thread" model)"
MANAGED_EFFORT="$(read_toml_value "$USER_CONFIG" "models.new_thread" model_reasoning_effort)"
MANAGED_TIER="$(read_toml_value "$USER_CONFIG" "models.new_thread" service_tier)"

CONFIGURED_MODEL="${MANAGED_MODEL:-${PROJECT_MODEL:-$USER_MODEL}}"
CONFIGURED_EFFORT="${MANAGED_EFFORT:-${PROJECT_EFFORT:-$USER_EFFORT}}"
CONFIGURED_TIER="${MANAGED_TIER:-${PROJECT_TIER:-$USER_TIER}}"

if [[ -n "$CURRENT_MODEL" ]]; then
  EFFECTIVE_MODEL="$CURRENT_MODEL"
  MODEL_TRUTH_LEVEL="runtime_verified"
  MODEL_SOURCE="explicit_runtime_context"
elif [[ -n "$CONFIGURED_MODEL" ]]; then
  EFFECTIVE_MODEL="$CONFIGURED_MODEL"
  MODEL_TRUTH_LEVEL="configured_default_only"
  MODEL_SOURCE="config"
else
  EFFECTIVE_MODEL=""
  MODEL_TRUTH_LEVEL="unknown"
  MODEL_SOURCE="none"
fi

if [[ -n "$CURRENT_EFFORT" ]]; then
  EFFECTIVE_EFFORT="$CURRENT_EFFORT"
  EFFORT_SOURCE="explicit_runtime_context"
else
  EFFECTIVE_EFFORT="$CONFIGURED_EFFORT"
  EFFORT_SOURCE="$([[ -n "$CONFIGURED_EFFORT" ]] && printf config || printf none)"
fi

if [[ -n "$CURRENT_SERVICE_TIER" ]]; then
  EFFECTIVE_TIER="$CURRENT_SERVICE_TIER"
  TIER_SOURCE="explicit_runtime_context"
else
  EFFECTIVE_TIER="$CONFIGURED_TIER"
  TIER_SOURCE="$([[ -n "$CONFIGURED_TIER" ]] && printf config || printf none)"
fi

CATALOG_JSON="$(codex debug models 2>/dev/null || true)"
if ! jq -e '.models | type == "array"' >/dev/null 2>&1 <<<"$CATALOG_JSON"; then
  CATALOG_JSON='{"models":[]}'
  CATALOG_STATUS="unavailable"
else
  CATALOG_STATUS="readable"
fi

CATALOG_MODELS="$(jq '[.models[] | {
  slug,
  display_name,
  description,
  visibility,
  priority,
  default_reasoning_level,
  supported_reasoning_levels: [.supported_reasoning_levels[]?.effort],
  additional_speed_tiers,
  service_tiers
}]' <<<"$CATALOG_JSON")"

if [[ -n "$EFFECTIVE_MODEL" ]]; then
  MODEL_CATALOG_STATE="$(jq -r --arg id "$EFFECTIVE_MODEL" '
    ([.[] | select(.slug == $id)] | first) as $match |
    if $match == null then "absent"
    elif $match.visibility == "list" then "visible"
    else "hidden"
    end
  ' <<<"$CATALOG_MODELS")"
else
  MODEL_CATALOG_STATE="unknown"
fi

CODEX_VERSION="$(codex --version 2>/dev/null | head -n 1)"

jq -n \
  --arg status ok \
  --arg codex_version "$CODEX_VERSION" \
  --arg user_config "$USER_CONFIG" \
  --arg project_config "$PROJECT_CONFIG" \
  --arg runtime_model "$CURRENT_MODEL" \
  --arg runtime_effort "$CURRENT_EFFORT" \
  --arg runtime_tier "$CURRENT_SERVICE_TIER" \
  --arg configured_model "$CONFIGURED_MODEL" \
  --arg configured_effort "$CONFIGURED_EFFORT" \
  --arg configured_tier "$CONFIGURED_TIER" \
  --arg effective_model "$EFFECTIVE_MODEL" \
  --arg effective_effort "$EFFECTIVE_EFFORT" \
  --arg effective_tier "$EFFECTIVE_TIER" \
  --arg truth_level "$MODEL_TRUTH_LEVEL" \
  --arg model_source "$MODEL_SOURCE" \
  --arg effort_source "$EFFORT_SOURCE" \
  --arg tier_source "$TIER_SOURCE" \
  --arg catalog_status "$CATALOG_STATUS" \
  --arg model_catalog_state "$MODEL_CATALOG_STATE" \
  --argjson catalog_models "$CATALOG_MODELS" \
  '{
    status: $status,
    codex_cli_version: $codex_version,
    runtime_context: {
      model: ($runtime_model | select(length > 0) // null),
      reasoning_effort: ($runtime_effort | select(length > 0) // null),
      service_tier: ($runtime_tier | select(length > 0) // null),
      verified: ($runtime_model | length > 0)
    },
    configured_defaults: {
      model: ($configured_model | select(length > 0) // null),
      reasoning_effort: ($configured_effort | select(length > 0) // null),
      service_tier: ($configured_tier | select(length > 0) // null),
      user_config_path: $user_config,
      project_config_path: $project_config,
      project_trust_verified: false
    },
    effective_context_for_routing: {
      model: ($effective_model | select(length > 0) // null),
      reasoning_effort: ($effective_effort | select(length > 0) // null),
      service_tier: ($effective_tier | select(length > 0) // null),
      truth_level: $truth_level,
      model_source: $model_source,
      effort_source: $effort_source,
      tier_source: $tier_source,
      model_catalog_state: $model_catalog_state
    },
    catalog: {
      status: $catalog_status,
      source: "codex debug models",
      models: $catalog_models
    },
    did_not_prove: [
      "A configured default is not proof of the model running in the current session.",
      "Catalog visibility is not proof that a real launch will succeed for this account.",
      "This probe does not read credentials or authentication files."
    ],
    redline_check: {
      secrets_read: false,
      model_self_report_used: false,
      config_modified: false,
      external_model_call_made: false
    }
  }'
