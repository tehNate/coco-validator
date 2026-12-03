# CoCo node / validator deploy toolkit

Small, explicit scripts for a CoCo mainnet node. They are deliberately
conservative: no seeds, no automatic `setCode`, no automatic key generation.

**Current mainnet:** **spec 111**, genesis
`0xb5fa1bef946096bd2cf814d3a284702583b248f4db8d8d1e13dc027239dd0e2f`.
The pinned mainnet genesis chain spec (genesis runtime spec 104, upgraded on-chain to spec 111) is in
[`chain-spec/mainnet-spec.json`](chain-spec/mainnet-spec.json) (it syncs
forward to spec 111/112) and includes the public bootnodes
`178.105.182.110:30333` and `37.27.192.166:30333`.

**Spec 112 release:** `spec112-20261203` in
[`coco-validator-releases`](https://github.com/tehNate/coco-validator-releases/releases/tag/spec112-20261203).
Spec 112 is the user-hosted bridge runtime. It is **not live** until the
approved `setCode`; a spec 112 node binary can sync the live spec 111 chain.

## Profiles

| Profile | Use | Consensus |
|---|---|---|
| `validator` | Mainnet authority node | `--validator`, keys from the local keystore |
| `full` | RPC / sentry / archive | no `--validator` |

Both use `--sync full` and the same `/etc/coco/mainnet-spec.json` genesis file.
Validator keys live in the base path's `chains/coco-mainnet/keystore`; this
toolkit never creates or prints them.

## One-command install

The installer downloads the published spec 112 binary and the pinned chain
spec, verifies both SHA-256 hashes, installs the systemd unit, and refuses to
start a validator without Aura/GRANDPA keys.

```bash
curl -fsSL https://raw.githubusercontent.com/tehNate/coco-validator/main/install-coco-validator.sh \
  -o /tmp/install-coco-validator.sh
sudo bash /tmp/install-coco-validator.sh --profile full --name Main2
```

Validator (after the keystore is installed):

```bash
sudo bash /tmp/install-coco-validator.sh --profile validator --name Main2
```

Options:

```text
--profile validator|full      default full
--name NAME                   default hostname
--base-path DIR               default /var/lib/coco-chain
--p2p-port N / --rpc-port N   defaults 30333 / 9944
--peer MULTIADDR              repeatable
--tag TAG                     default spec112-20261203
--expect-live-spec N          default 111; use 112 only after the upgrade
--dry-run                     download + verify, print actions
--no-start                    install but do not start
```

The installer does **not** create keys, does not enable unsafe RPC, and does
not run `setCode`. It installs the spec 112 binary, which is compatible with
the live spec 111 chain.

## Manual install

```bash
# 0. Install the pinned chain spec.
sudo install -D -m 0644 chain-spec/mainnet-spec.json /etc/coco/mainnet-spec.json

# 1. Download the spec 112 binary + its .sha256 sidecar from
#    https://github.com/tehNate/coco-validator-releases/releases/tag/spec112-20261203

# 2. Preflight the RPC you intend to trust (read-only).
./preflight.sh --rpc http://127.0.0.1:9944 --expected-spec 111

# 3. Install/refresh a full node. The installer refuses an unverified binary.
sudo ./install-node.sh \
  --binary /root/coco-node-spec112-linux-x86_64 \
  --profile full \
  --name Main2 \
  --peer /ip4/178.105.182.110/tcp/30333/p2p/12D3KooWGA9J7kV1siqeMNRNPRGnhLkFDb4SBPYcKLQQzcMqG8RW \
  --peer /ip4/37.27.192.166/tcp/30333/p2p/12D3KooWKyZTEjUSFC1tpMZMHyeREYfpqGfQbV3FP1GSke2d3i8G

# 4. Install a validator only after the node is fully synced and the best
#    hash matches the trusted RPC at the same height.
sudo ./install-node.sh \
  --binary /root/coco-node-spec112-linux-x86_64 \
  --profile validator \
  --name Main2 \
  --base-path /var/lib/coco-chain \
  --peer /ip4/178.105.182.110/tcp/30333/p2p/12D3KooWGA9J7kV1siqeMNRNPRGnhLkFDb4SBPYcKLQQzcMqG8RW \
  --peer /ip4/37.27.192.166/tcp/30333/p2p/12D3KooWKyZTEjUSFC1tpMZMHyeREYfpqGfQbV3FP1GSke2d3i8G

# 5. Health (spec 111 until the approved upgrade; 112 after it).
./healthcheck.sh --rpc http://127.0.0.1:9944 --expected-spec 111
```

If the release does not include a `.sha256` sidecar, pass it explicitly:

```bash
sudo ./install-node.sh --binary ./coco-node-spec112-linux-x86_64 \
  --sha256 <64-hex-hash> --profile full --name Main2
```

## Spec 112 artifacts

| Item | SHA-256 |
|---|---|
| Node binary `coco-node-spec112-linux-x86_64` | `e03a9edc7dc19b58c06f9795840f65dc3fb2321bda88c5343d210a2974b5a3c0` |
| Runtime WASM `spec112.compact.compressed.wasm` | `3db312dd7aa6427db520468a07ac6feb250fcd70c68df63a7964276202db5966` |
| Rollback WASM `spec111-rollback.wasm` | `ca9fd206e2c6b849921df437ace19e84f13be641ecac399e2107f4e750c8b4e7` |
| Chain spec `mainnet-spec.json` | `d8e2644e5e693ff6e3dbbcfc1c3d47fab3e9b2710e3b71f6d11d9b227ec4a2e5` |

Substrate WASM embeds source paths. The published WASM hash is the artifact
that passed the spec 111 → 112 → 111 → 112 rehearsal. Do not substitute a
locally rebuilt WASM without re-running the full upgrade/rollback rehearsal.

## Runtime upgrade / rollback

`setCode` is **not** automated here. The mainnet upgrade requires written
approval, a maintenance window, the spec 112 WASM hash, and the spec 111
rollback WASM. The runtime-side notes are in
[`docs/SPEC112.md`](https://github.com/tehNate/coco-node/blob/spec112/docs/SPEC112.md)
and the server runbook is `docs/SPEC112_UPGRADE_PLAN.md` in the CoCo repo.

After the approved upgrade:

```bash
./healthcheck.sh --rpc http://127.0.0.1:9944 --expected-spec 112
curl -fsS -H 'content-type: application/json' \
  -d '{"id":1,"jsonrpc":"2.0","method":"state_getRuntimeVersion","params":[]}' \
  http://127.0.0.1:9944
```

If the upgrade fails, submit `setCode` with `spec111-rollback.wasm`, restore
the previous binary with `rollback.sh --backup-dir /root/backups/coco-node-install-...`,
and restart the service.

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
  See `docs/SPEC112.md` in the node repository.
- RPC is safe and local-only by default. Do not add `--rpc-methods=unsafe`,
  `--unsafe-rpc-external`, or `--rpc-cors=all` on a validator.
- This toolkit is GPL-3.0; the node/runtime source is AGPL-3.0 (see the source
  repository's LICENSE).

## Files

```
install-coco-validator.sh    one-command download + verify + install
preflight.sh                 chain/genesis/spec/peers/finality/disk checks
healthcheck.sh               runtime health + finality gap
install-node.sh              verify binary, install chain spec, systemd unit
rollback.sh                  restore a previous binary/unit
check-chain-port.sh          port guard for ExecStartPre
coco-node.service.template   hardened systemd unit template
chain-spec/mainnet-spec.json pinned mainnet chain spec with public bootnodes
```
