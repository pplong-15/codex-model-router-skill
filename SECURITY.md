# Security Policy

## Secret Boundary

Do not store or print API keys, tokens, cookies, passwords, account identifiers, auth files, or private provider configuration.

The probe is intentionally limited to non-secret routing fields in Codex config. It does not inspect authentication storage.

## Automatic Execution

`--execute` starts a real Codex run and may consume quota. Keep it behind explicit user or local-policy opt-in.

Task text is passed as an argument array, not evaluated as shell code.

## Configuration

The router never silently overwrites `~/.codex/config.toml`. It returns a proposed patch for review.

## Reporting

Report unsafe patterns without including real credentials, private config, or user data.
