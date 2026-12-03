#!/usr/bin/env bash
# One-command CoCo node/validator installer.
#
# Downloads the published spec 112 binary and the pinned mainnet chain spec,
# verifies both, then calls install-node.sh. It never creates or prints keys.
#
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

NETWORK="mainnet"
PROFILE="full"
NAME="$(hostname -s 2>/dev/null || echo coco-node)"
BASE="/var/lib/coco-chain"
P2P=30333
RPC=9944
TAG="spec112-20261203"
BINARY_NAME="coco-node-spec112-linux-x86_64"
CHAIN_SPEC_SHA256="d8e2644e5e693ff6e3dbbcfc1c3d47fab3e9b2710e3b71f6d11d9b227ec4a2e5"
EXPECT_LIVE_SPEC="111"
DRY=0
START=1
PEERS=()
REPO_DIR=""
REPO_REF="main"
BINARY_URL=""

usage() {
  cat <<USAGE
usage: $0 [options]
  --network mainnet             only mainnet is supported
  --profile validator|full      default full; validator requires existing keys
  --name NAME                   node name (default hostname)
  --base-path DIR               default /var/lib/coco-chain
  --p2p-port N                  default 30333
  --rpc-port N                  default 9944
  --peer MULTIADDR              reserved peer, repeatable
  --tag TAG                     release tag (default $TAG)
  --binary-url URL              override the release binary URL
  --repo-ref REF                validator repo ref for scripts (default main)
  --repo-dir DIR                use a local coco-validator checkout
  --expect-live-spec N          healthcheck expectation (default 111; 112 after upgrade)
  --dry-run                     download + verify, print actions, do not install
  --no-start                    install but do not start the service
  -h, --help                    show this help

Mainnet is spec 111 until the approved setCode. The spec 112 binary can sync
the live chain; pass --expect-live-spec 112 only after the upgrade.
USAGE
}
while [ $# -gt 0 ]; do
  case "$1" in
    --network) NETWORK="$2"; shift 2 ;;
    --profile) PROFILE="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --base-path) BASE="$2"; shift 2 ;;
    --p2p-port) P2P="$2"; shift 2 ;;
    --rpc-port) RPC="$2"; shift 2 ;;
    --peer) PEERS+=("$2"); shift 2 ;;
    --tag) TAG="$2"; shift 2 ;;
    --binary-url) BINARY_URL="$2"; shift 2 ;;
    --repo-ref) REPO_REF="$2"; shift 2 ;;
    --repo-dir) REPO_DIR="$2"; shift 2 ;;
    --expect-live-spec) EXPECT_LIVE_SPEC="$2"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --no-start) START=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown arg: $1" >&2; usage; exit 2 ;;
  esac
done

[ "$NETWORK" = "mainnet" ] || { echo "only --network mainnet is supported" >&2; exit 2; }
case "$PROFILE" in validator|full) ;; *) echo "--profile must be validator or full" >&2; exit 2 ;; esac
case "$EXPECT_LIVE_SPEC" in 111|112) ;; *) echo "--expect-live-spec must be 111 or 112" >&2; exit 2 ;; esac
[ "$(id -u)" = "0" ] || [ "$DRY" = "1" ] || { echo "run as root" >&2; exit 1; }
for c in curl sha256sum tar; do command -v "$c" >/dev/null 2>&1 || { echo "missing $c" >&2; exit 1; }; done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/coco-install.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

if [ -z "$BINARY_URL" ]; then
  BINARY_URL="https://github.com/tehNate/coco-validator-releases/releases/download/${TAG}/${BINARY_NAME}"
fi

echo "==> release $TAG"
echo "==> downloading binary"
curl -fL --retry 3 --connect-timeout 15 -o "$TMP/$BINARY_NAME" "$BINARY_URL"
curl -fL --retry 3 --connect-timeout 15 -o "$TMP/$BINARY_NAME.sha256" "$BINARY_URL.sha256"
chmod 0755 "$TMP/$BINARY_NAME"

EXPECTED_HASH="$(awk 'NR==1 {print $1}' "$TMP/$BINARY_NAME.sha256")"
[ "${#EXPECTED_HASH}" = "64" ] || { echo "invalid checksum sidecar" >&2; exit 5; }
ACTUAL_HASH="$(sha256sum "$TMP/$BINARY_NAME" | awk '{print $1}')"
[ "$ACTUAL_HASH" = "$EXPECTED_HASH" ] || {
  echo "REFUSING: binary SHA-256 mismatch" >&2
  echo "expected $EXPECTED_HASH" >&2
  echo "actual   $ACTUAL_HASH" >&2
  exit 5
}
echo "verified binary sha256 $ACTUAL_HASH"

if [ -n "$REPO_DIR" ]; then
  REPO="$REPO_DIR"
else
  echo "==> downloading validator scripts ($REPO_REF)"
  curl -fL --retry 3 --connect-timeout 15 -o "$TMP/validator.tar.gz" \
    "https://github.com/tehNate/coco-validator/archive/refs/heads/${REPO_REF}.tar.gz"
  tar xzf "$TMP/validator.tar.gz" -C "$TMP"
  REPO="$(find "$TMP" -maxdepth 1 -type d -name 'coco-validator-*' | head -1)"
fi
[ -n "${REPO:-}" ] && [ -x "$REPO/install-node.sh" ] || {
  echo "validator scripts not found; use --repo-dir" >&2
  exit 4
}

CHAIN_SPEC="$REPO/chain-spec/mainnet-spec.json"
[ -f "$CHAIN_SPEC" ] || { echo "missing pinned chain spec: $CHAIN_SPEC" >&2; exit 4; }
SPEC_HASH="$(sha256sum "$CHAIN_SPEC" | awk '{print $1}')"
[ "$SPEC_HASH" = "$CHAIN_SPEC_SHA256" ] || {
  echo "REFUSING: pinned chain spec hash mismatch" >&2
  echo "expected $CHAIN_SPEC_SHA256" >&2
  echo "actual   $SPEC_HASH" >&2
  exit 5
}
echo "verified chain spec sha256 $SPEC_HASH"

INSTALL_ARGS=(
  --binary "$TMP/$BINARY_NAME"
  --sha256 "$EXPECTED_HASH"
  --profile "$PROFILE"
  --name "$NAME"
  --base-path "$BASE"
  --chain-spec /etc/coco/mainnet-spec.json
  --p2p-port "$P2P"
  --rpc-port "$RPC"
)
for p in "${PEERS[@]:-}"; do [ -n "$p" ] && INSTALL_ARGS+=(--peer "$p"); done
[ "$START" = "1" ] || INSTALL_ARGS+=(--no-start)
[ "$DRY" = "1" ] && INSTALL_ARGS+=(--dry-run)

if [ "$DRY" = "1" ]; then
  echo "==> dry run: would install $CHAIN_SPEC -> /etc/coco/mainnet-spec.json"
  echo "==> dry run: install-node.sh ${INSTALL_ARGS[*]}"
  EXPECTED_SPEC="$EXPECT_LIVE_SPEC" "$REPO/install-node.sh" "${INSTALL_ARGS[@]}"
  echo "dry run complete; no changes made"
  exit 0
fi

install -d -m 0755 /etc/coco
if [ -f /etc/coco/mainnet-spec.json ]; then
  cp -a /etc/coco/mainnet-spec.json "/etc/coco/mainnet-spec.json.bak.$(date -u +%Y%m%dT%H%M%SZ)"
fi
install -m 0644 "$CHAIN_SPEC" /etc/coco/mainnet-spec.json

echo "==> installing node"
EXPECTED_SPEC="$EXPECT_LIVE_SPEC" "$REPO/install-node.sh" "${INSTALL_ARGS[@]}"

echo
echo "==> installed $PROFILE node '$NAME'"
echo "Health:   $REPO/healthcheck.sh --rpc http://127.0.0.1:$RPC --expected-spec $EXPECT_LIVE_SPEC"
echo "Preflight:$REPO/preflight.sh   --rpc http://127.0.0.1:$RPC --expected-spec $EXPECT_LIVE_SPEC"
echo "Logs:     journalctl -u coco-node -f"
echo
echo "Mainnet is spec 111 until the approved setCode. After the upgrade, use"
echo "--expect-live-spec 112 and verify the runtime version before restarting"
echo "validators. The spec 112 WASM is for the setCode, not an automatic upgrade."
