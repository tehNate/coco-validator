# CoCo node / validator deploy toolkit

Small, explicit scripts for a CoCo mainnet node. They are deliberately
conservative: no seeds, no `setCode`, no automatic key generation.

**Current mainnet:** **spec 111**, genesis
`0xb5fa1bef946096bd2cf814d3a284702583b248f4db8d8d1e13dc027239dd0e2f`.
The pinned mainnet genesis chain spec (genesis runtime spec 104, upgraded on-chain to spec 111) is in
[`chain-spec/mainnet-spec.json`](chain-spec/mainnet-spec.json) (it syncs
forward to spec 111) and includes the public bootnodes
`178.105.182.110:30333` and `37.27.192.166:30333`.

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
# 0. Install the pinned chain spec and a checksum.
sudo install -D -m 0644 chain-spec/mainnet-spec.json /etc/coco/mainnet-spec.json

# 1. Download the spec-111 binary + its .sha256 sidecar from
#    https://github.com/tehNate/coco-validator-releases/releases
#    and place both in the same directory.

# 2. Preflight the RPC you intend to trust (read-only).
./preflight.sh --rpc http://127.0.0.1:9944 --expected-spec 111

# 3. Install/refresh a full node. The installer refuses an unverified binary.
sudo ./install-node.sh \
  --binary /root/coco-node-spec111-linux-x86_64 \
  --profile full \
  --name Main2 \
  --peer /ip4/178.105.182.110/tcp/30333/p2p/12D3KooWGA9J7kV1siqeMNRNPRGnhLkFDb4SBPYcKLQQzcMqG8RW \
  --peer /ip4/37.27.192.166/tcp/30333/p2p/12D3KooWKyZTEjUSFC1tpMZMHyeREYfpqGfQbV3FP1GSke2d3i8G

# 4. Install a validator only after the node is fully synced and the best
#    hash matches the trusted RPC at the same height.
sudo ./install-node.sh \
  --binary /root/coco-node-spec111-linux-x86_64 \
  --profile validator \
  --name Main2 \
  --base-path /var/lib/coco-chain \
  --peer /ip4/178.105.182.110/tcp/30333/p2p/12D3KooWGA9J7kV1siqeMNRNPRGnhLkFDb4SBPYcKLQQzcMqG8RW \
  --peer /ip4/37.27.192.166/tcp/30333/p2p/12D3KooWKyZTEjUSFC1tpMZMHyeREYfpqGfQbV3FP1GSke2d3i8G

# 5. Health
./healthcheck.sh --rpc http://127.0.0.1:9944 --expected-spec 111
```

If the release does not include a `.sha256` sidecar, pass it explicitly:

```bash
sudo ./install-node.sh --binary ./coco-node-spec111-linux-x86_64 \
  --sha256 <64-hex-hash> --profile full --name Main2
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
- RPC is safe and local-only by default. Do not add `--rpc-methods=unsafe`,
  `--unsafe-rpc-external`, or `--rpc-cors=all` on a validator.
- This toolkit is GPL-3.0; the node/runtime source is AGPL-3.0 (see the source
  repository's LICENSE).

## Files

```
preflight.sh                 chain/genesis/spec/peers/finality/disk checks
healthcheck.sh               runtime health + finality gap
install-node.sh              verify binary, install chain spec, systemd unit
rollback.sh                  restore a previous binary/unit
check-chain-port.sh          port guard for ExecStartPre
coco-node.service.template   hardened systemd unit template
chain-spec/mainnet-spec.json pinned spec-111 chain spec with public bootnodes
```
