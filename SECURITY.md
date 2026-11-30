# Security

This toolkit handles validator service units and ports, not keys. It never
creates, copies, or prints mnemonics/keystores.

- Report vulnerabilities through GitHub private vulnerability reporting.
- Never commit seeds, keystores, `.env` files, or SSH keys.
- Runtime upgrades (`setCode`) are out of scope; they need written approval,
  a second reviewer, and a rollback wasm.
