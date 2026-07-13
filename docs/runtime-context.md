# Runtime Context Probe

## Identity Rule

The model must not identify itself from its own prose. A system prompt may say a family name while the host uses a more specific model, alias, preview, or managed route.

## Evidence Levels

1. `runtime_verified`: the Codex host or caller supplied current-session metadata.
2. `configured_default_only`: config contains a model, but the running task was not verified.
3. `catalog_visible`: the model appears in `codex debug models`, but launch success is not proven.
4. `launch_verified`: a real run started and returned usable output.

## Config Scope

Codex supports user config at `~/.codex/config.toml` and trusted project overrides at `.codex/config.toml`. The probe reports project values but sets `project_trust_verified=false`, because only Codex itself can confirm whether a project was trusted and loaded.

## Safe Fields

The probe reads only these non-secret routing keys:

```text
model
model_reasoning_effort
service_tier
models.new_thread.model
models.new_thread.model_reasoning_effort
models.new_thread.service_tier
```

It does not read auth storage, tokens, cookies, provider credentials, or environment secrets.
