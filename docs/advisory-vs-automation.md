# Advisory And Automation

## Advisory

Advisory mode is safe for any task. It probes, routes, compares, and returns exact instructions. It does not modify config or launch a new model.

For an interactive task, the user or host can apply the recommendation through `/model` or the model switcher. Re-probe after switching before claiming success.

## Automatic Next Run

The supported automation path launches a new non-interactive task:

```bash
codex exec -m <model> -c 'model_reasoning_effort="<effort>"' '<prompt>'
```

The router builds an argument array rather than an interpolated shell string. This reduces shell-injection risk from task text.

## Future Defaults

The router returns a TOML patch but does not silently write it. A future default changes later tasks and should be reviewed as a persistent configuration decision.

## Current Session

A child script cannot change the model already executing its parent task. Current-session automation requires a host-provided control action. Without that action, the correct result is:

```text
HOST_CONTROL_REQUIRED
```

This is a product boundary, not a routing failure.
