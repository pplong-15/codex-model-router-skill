# Reasoning Speed Policy

Model choice and reasoning speed are independent decisions.

| Effort | Use | Avoid |
| --- | --- | --- |
| `low` | Clear, short, reversible, low-risk work | Ambiguous architecture or final audit |
| `medium` | Routine coding, research, and document work | Repeated blockers or high-cost errors |
| `high` | Complex debugging, multi-file changes, multi-source synthesis | Mechanical bulk work |
| `xhigh` | Hardest problems, verifier work, high-stakes tradeoffs | Default use for ordinary tasks |

The `fast` service tier is separate. It requests faster serving and may increase usage. The router enables it only with `--prefer-fast` and only when the live catalog says the selected model supports it.

If the selected model does not support the requested effort, the router falls back to the model's catalog default and records that the desired effort was unsupported.
