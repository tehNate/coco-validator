# CoCo node / validator deploy toolkit

Small, explicit scripts for a CoCo mainnet node. They are deliberately
conservative: no seeds, no `setCode`, no automatic key generation.

## Profiles

| Profile | Use | Consensus |
|---|---|---|
| `validator` | Mainnet authority node | `--validator`, keys from the local keystore |
| `full` | RPC / sentry / archive | no `--validator` |

Both use `--sync full` and the same `/etc/coco/mainnet-spec.json` genesis file.
Validator keys live in the base path's `chains/coco-mainnet/keystore`; this
toolkit never creates or prints them.

## Quick start

```bash
# 1. Preflight the RPC you intend to trust (read-only)
./preflight.sh --rpc http://127.0.0.1:9944 --expected-spec 110

# 2. Install/refresh a full node
sudo ./install-node.sh \
  --binary /root/coco-node-spec110 \
  --profile full \
  --name Main2 \
  --peer /ip4/<trusted-ip>/tcp/30333/p2p/<peer-id>

# 3. Install a validator only after the node is fully synced and the best
#    hash matches the trusted RPC at the same height.
sudo ./install-node.sh \
  --binary /root/coco-node-spec110 \
  --profile validator \
  --name Main2 \
  --base-path /var/lib/coco-chain \
  --peer /ip4/<trusted-ip>/tcp/30333/p2p/<peer-id>

# 4. Health
./healthcheck.sh --rpc http://127.0.0.1:9944 --expected-spec 110
```

## Safety rules

- Never put a mnemonic, seed, private key, keystore password, or `.env` in this
  repository. Use `/etc/coco` with mode 600 and root ownership.
- A validator must not be started until its best block hash matches the
  trusted chain at the same height. The scripts print the check; they do not
  bypass it.
- `--sync full` is intentional. `fast-unsafe` is for recovery/lab nodes, not
  validators.
- Runtime upgrades (`setCode`) are **not** automated here. They need a written
  per-change approval, a second reviewer, a wasm hash, and a rollback wasm.
  See `docs/SPEC111_UPGRADE.md` in the CoCo repo.
- This toolkit is GPL-3.0; the node/runtime source is AGPL-3.0 (see the source
  repository's LICENSE).

## Files

```
preflight.sh                 chain/genesis/spec/peers/finality/disk checks
healthcheck.sh               runtime health + finality gap
install-node.sh              install binary, chain spec, systemd unit
rollback.sh                  restore a previous binary/unit
check-chain-port.sh          port guard for ExecStartPre
coco-node.service.template   systemd unit template
```
