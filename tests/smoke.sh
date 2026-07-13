#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

for dependency in bash codex jq awk; do
  command -v "$dependency" >/dev/null 2>&1 || { echo "FAIL missing dependency: $dependency"; exit 1; }
done

"$ROOT/scripts/probe_codex_context.sh" >"$TMP_DIR/probe.json"
jq -e '
  .status == "ok" and
  (.catalog.models | type == "array") and
  (.redline_check.secrets_read == false) and
  (.did_not_prove | length >= 3)
' "$TMP_DIR/probe.json" >/dev/null

SCENES=(
  quick_answer
  simple_edit
  code_change
  multi_file_refactor
  debugging
  architecture_design
  review_verifier
  long_context_handoff
  ocr_document_extraction
  web_research
  batch_formatting
  high_stakes_analysis
)

for scene in "${SCENES[@]}"; do
  output="$TMP_DIR/$scene.json"
  "$ROOT/scripts/route_codex_model.sh" --scene "$scene" --mode advisory >"$output"
  jq -e \
    --arg scene "$scene" '
      .status == "route_ready" and
      .task.scene == $scene and
      (.recommendation.executable_model | length > 0) and
      (.recommendation.executable_reasoning_effort | IN("low", "medium", "high", "xhigh")) and
      .action.execute == false and
      .redline_check.user_config_modified == false
    ' "$output" >/dev/null
done

"$ROOT/scripts/route_codex_model.sh" \
  --scene code_change \
  --mode auto \
  --scope next-run >"$TMP_DIR/auto-dry.json"
jq -e '.action.status == "auto_dry_run" and .action.execute == false' "$TMP_DIR/auto-dry.json" >/dev/null

set +e
"$ROOT/scripts/route_codex_model.sh" \
  --scene code_change \
  --mode auto \
  --scope current \
  --execute >"$TMP_DIR/current-session.json" 2>"$TMP_DIR/current-session.err"
CURRENT_EXIT=$?
set -e
[[ "$CURRENT_EXIT" -eq 3 ]]
jq -e '.action.status == "HOST_CONTROL_REQUIRED" and .redline_check.current_session_hot_switch_claimed == false' "$TMP_DIR/current-session.json" >/dev/null

for json_file in "$ROOT"/templates/*.json; do
  jq -e . "$json_file" >/dev/null
done

echo "PASS probe=1 scenes=${#SCENES[@]} auto_dry_run=1 current_session_fail_closed=1 json_templates=3"
