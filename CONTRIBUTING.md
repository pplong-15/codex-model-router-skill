# Contributing

Contributions should preserve these rules:

- Read live Codex model metadata before routing.
- Keep model capability separate from reasoning effort and service speed.
- Add new scenes to both the route table and smoke test.
- Never treat catalog visibility as launch proof.
- Never add credentials, private config, or account-specific model access claims.
- Keep current-session automation fail-closed unless a real host-control interface is implemented and verified.

Run:

```bash
./tests/smoke.sh
```
