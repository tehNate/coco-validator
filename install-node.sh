#!/usr/bin/env bash
# Install/refresh one CoCo node. Never creates or prints keys.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

PROFILE="full"
BINARY=""
NAME="$(hostname -s)"
BASE="/var/lib/coco-chain"
CHAIN_SPEC="/etc/coco/mainnet-spec.json"
P2P=30333
RPC=9944
SHA256=""
PEERS=()
DRY=0
START=1

usage() {
  cat <<USAGE
usage: $0 --binary PATH --profile validator|full [options]
  --binary PATH        coco-node binary (required)
  --profile NAME       validator or full (default full)
  --name NAME          node name (default hostname)
  --base-path DIR      default /var/lib/coco-chain
  --chain-spec PATH    default /etc/coco/mainnet-spec.json
  --p2p-port N         default 30333
  --rpc-port N         default 9944
  --sha256 HASH        required binary SHA-256 (or place PATH.sha256)
  --peer MULTIADDR     reserved peer, repeatable
  --dry-run            print actions only
  --no-start           install but do not start
USAGE
}
while [ $# -gt 0 ]; do
  case "$1" in
    --binary) BINARY="$2"; shift 2 ;;
    --profile) PROFILE="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --base-path) BASE="$2"; shift 2 ;;
    --chain-spec) CHAIN_SPEC="$2"; shift 2 ;;
    --p2p-port) P2P="$2"; shift 2 ;;
    --rpc-port) RPC="$2"; shift 2 ;;
    --sha256) SHA256="$2"; shift 2 ;;
    --peer) PEERS+=("$2"); shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --no-start) START=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown arg: $1" >&2; usage; exit 2 ;;
  esac
done

[ -n "$BINARY" ] || { echo "--binary required" >&2; usage; exit 2; }
[ -x "$BINARY" ] || { echo "binary not executable: $BINARY" >&2; exit 2; }

# Refuse to install an unverified binary. The release ships a sidecar
# "<binary>.sha256"; --sha256 can also be supplied explicitly.
if [ -z "$SHA256" ] && [ -f "$BINARY.sha256" ]; then
  SHA256="$(awk 'NR==1 {print $1}' "$BINARY.sha256")"
fi
if [ -z "$SHA256" ]; then
  echo "REFUSING install: no SHA-256 supplied and no $BINARY.sha256 sidecar" >&2
  echo "Use --sha256 <hash> or download the official release checksum." >&2
  exit 5
fi
SHA256="${SHA256#sha256:}"
ACTUAL_SHA="$(sha256sum "$BINARY" | awk '{print $1}')"
if [ "$ACTUAL_SHA" != "$SHA256" ]; then
  echo "REFUSING install: binary SHA-256 mismatch" >&2
  echo "expected $SHA256" >&2
  echo "actual   $ACTUAL_SHA" >&2
  exit 5
fi
echo "verified binary sha256 $ACTUAL_SHA"
case "$PROFILE" in validator|full) ;; *) echo "profile must be validator or full" >&2; exit 2 ;; esac
if [ "$PROFILE" = "validator" ]; then
  KEYDIR="$BASE/chains/coco-mainnet/keystore"
  if ! find "$KEYDIR" -maxdepth 1 -type f 2>/dev/null | grep -q .; then
    echo "REFUSING validator start: no keys in $KEYDIR" >&2
    echo "Install the Aura/GRANDPA keystore first; this script never creates keys." >&2
    exit 3
  fi
fi

ARGS="--chain $CHAIN_SPEC --base-path=$BASE --port=$P2P --rpc-port=$RPC --rpc-methods safe --name \"$NAME\" --no-mdns --no-prometheus --no-telemetry --db-cache 256 --pool-type single-state --pool-limit 512 --sync full"
for p in "${PEERS[@]:-}"; do [ -n "$p" ] && ARGS="$ARGS --reserved-nodes $p"; done
[ "${#PEERS[@]}" -gt 0 ] && ARGS="$ARGS --reserved-only"
[ "$PROFILE" = "validator" ] && ARGS="--validator $ARGS"

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP="/root/backups/coco-node-install-$STAMP"
UNIT="/etc/systemd/system/coco-node.service"
TEMPLATE="$(cd "$(dirname "$0")" && pwd)/coco-node.service.template"

if [ "$DRY" = "1" ]; then
  echo "profile=$PROFILE name=$NAME base=$BASE p2p=$P2P rpc=$RPC"
  echo "binary=$BINARY chain_spec=$CHAIN_SPEC"
  echo "args=$ARGS"
  echo "backup=$BACKUP unit=$UNIT"
  exit 0
fi

[ "$(id -u)" = "0" ] || { echo "run as root" >&2; exit 1; }
mkdir -p "$BACKUP" "$(dirname "$CHAIN_SPEC")" "$BASE" /var/log/coco
[ -f /usr/local/bin/coco-node ] && cp -a /usr/local/bin/coco-node "$BACKUP/coco-node.previous" || true
[ -f "$UNIT" ] && cp -a "$UNIT" "$BACKUP/coco-node.service.previous" || true

install -m 0755 "$BINARY" /usr/local/bin/coco-node
if [ -f "$CHAIN_SPEC" ]; then :; else
  echo "chain spec missing: $CHAIN_SPEC" >&2
  exit 4
fi

install -m 0755 "$(cd "$(dirname "$0")" && pwd)/check-chain-port.sh" /usr/local/lib/coco/check-chain-port.sh
sed -e "s|@PROFILE@|$PROFILE|g" -e "s|@ARGS@|$ARGS|g" -e "s|@P2P@|$P2P|g" -e "s|@RPC@|$RPC|g" \
  "$TEMPLATE" > "$UNIT"
chmod 0644 "$UNIT"
systemctl daemon-reload
systemctl enable coco-node >/dev/null
if [ "$START" = "1" ]; then
  systemctl restart coco-node
  sleep 5
  systemctl is-active coco-node
  "$(cd "$(dirname "$0")" && pwd)/healthcheck.sh" --rpc "http://127.0.0.1:$RPC" || true
fi
echo "installed $PROFILE; backup=$BACKUP"
