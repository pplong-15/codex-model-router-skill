---
name: codex-model-router
description: Detect the current Codex model and reasoning effort, classify the task, and recommend or automatically launch the most suitable Codex model and speed. Use when the user asks which Codex model to use, wants model or reasoning-speed routing, asks to switch models, or wants automatic per-task model selection.
---

# Codex Model Router

Use this skill only for Codex model and reasoning-effort selection.

## Required Flow

1. Read the current user intent and applicable `AGENTS.md` before routing.
2. Run `scripts/probe_codex_context.sh` before naming the current model.
3. Classify the task into one scene from `templates/codex_task_route_table.json`.
4. Run `scripts/route_codex_model.sh --scene <scene> --mode advisory`.
5. Compare the verified or configured current context with the target route.
6. Return one decision: continue, change reasoning effort, change model and effort, or advisory because runtime context is unverified.
7. Use automatic execution only when the user or local policy has enabled it.
8. Record what was detected, what was recommended, what was executed, and what was not proven.

## Runtime Context Trust Order

Use this order:

1. Current-session metadata supplied by the Codex host.
2. Explicit launch arguments supplied by the caller.
3. Codex user/project configuration.
4. `codex debug models` catalog.
5. Model self-description: forbidden as identity evidence.

When host metadata is available, pass it to the probe:

```bash
./scripts/probe_codex_context.sh \
  --current-model "$CURRENT_MODEL_ID" \
  --current-effort "$CURRENT_REASONING_EFFORT"
```

If only config is available, say `configured_default_only`; do not say the running task was verified.

## Task Levels

- `S0`: quick answer, status, formatting, small extraction. Prefer a fast/small model and `low`.
- `S1`: ordinary code change, routine research, bounded debugging. Prefer an everyday model and `medium`.
- `S2`: multi-file refactor, architecture, difficult debugging, multi-source synthesis. Prefer a frontier model and `high`.
- `S3`: high-cost mistakes, security/final verification, repeated failure, deeply ambiguous work. Prefer the strongest confirmed model and `xhigh` when supported.

Use the lowest effort that can meet the acceptance test. Do not use `high` or `xhigh` merely because a task is long.

## Advisory Mode

Advisory mode never launches a model. It must return:

```text
detected_context
truth_level
task_scene
recommended_model
recommended_reasoning_effort
recommended_service_tier
match_decision
switch_instruction
did_not_prove
```

For an interactive current task, use `/model` or the host model switcher. Do not claim a hot switch occurred without fresh host metadata.

## Automation Mode

Automation has three distinct targets:

- `next-run`: supported by `codex exec -m ... -c model_reasoning_effort=...`.
- `future-default`: provide a reviewed `config.toml` patch; do not silently overwrite user config.
- `current-session`: only supported when the host exposes a real model-control action. Otherwise return `HOST_CONTROL_REQUIRED`.

Run a new task only after automatic mode is enabled:

```bash
./scripts/route_codex_model.sh \
  --task "$TASK_TEXT" \
  --mode auto \
  --scope next-run \
  --prompt "$TASK_TEXT" \
  --execute
```

Do not add `--allow-unlisted` unless the user explicitly accepts an unconfirmed catalog route.

## Model Availability

A model may be:

- `catalog_visible`: visible in the current `codex debug models` result.
- `configured_unverified`: present in config but absent from the refreshed catalog.
- `official_policy_only`: documented by OpenAI but not confirmed for this account.
- `launch_verified`: a real Codex run started and returned usable output.

Only `launch_verified` proves execution. Catalog visibility alone does not.

## Red Lines

- Never read or print API keys, tokens, cookies, or auth files.
- Never infer model identity from the model's prose.
- Never call a model `available` from documentation alone.
- Never silently change `~/.codex/config.toml`.
- Never claim current-session switching when only a next-run command was created.
- Never start a paid or quota-consuming run unless automatic execution was enabled.
- Never route solely by model name; check task, risk, acceptance test, effort, and live availability.
