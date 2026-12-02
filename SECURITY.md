# Security

This toolkit handles validator service units and ports, not keys. It never
creates, copies, or prints mnemonics/keystores.

## Rules

- Report vulnerabilities through GitHub private vulnerability reporting.
- Never commit seeds, keystores, `.env` files, SSH keys, API tokens, or
  personal information.
- Verify every node binary against its published SHA-256 before installing it.
  `install-node.sh` refuses an unverified binary.
- Runtime upgrades (`setCode`) are out of scope; they need written approval,
  a second reviewer, and a rollback wasm.
- Keep RPC on localhost with safe methods. Do not use
  `--rpc-methods=unsafe`, `--unsafe-rpc-external`, or `--rpc-cors=all` on a
  validator.
- Validator keys belong in the local keystore with mode 600, root ownership.
  Back them up encrypted and offline; never put them in this repository.

## Hardening checklist

- SSH: key-only, no root password login, fail2ban, restricted source IPs.
- UFW: allow only 22 (rate-limited), 30333 from trusted peers, and 443/80 for
  the website; never expose 9944 publicly.
- Systemd: the supplied unit enables `NoNewPrivileges`, `PrivateTmp`,
  `ProtectHome`, `ProtectSystem=full`, kernel/control-group protections, and
  restricted address families.
- Releases: SHA-256 checksums, source commit, SBOM/provenance, and signed tags.
- Monitoring: finality gap, peer count, disk, failed service restarts, and
  unexpected sudo/setCode/authorityRotation calls.
- Key custody: validator/treasury/sudo keys get independent encrypted offline
  backups and a tested restore procedure.
