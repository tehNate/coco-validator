#!/usr/bin/env bash
# Read-only preflight for a CoCo node RPC.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

RPC="${RPC:-http://127.0.0.1:9944}"
EXPECTED_CHAIN="${EXPECTED_CHAIN:-CoCo Mainnet}"
EXPECTED_GENESIS="${EXPECTED_GENESIS:-0xb5fa1bef946096bd2cf814d3a284702583b248f4db8d8d1e13dc027239dd0e2f}"
EXPECTED_SPEC="${EXPECTED_SPEC:-111}"
MIN_PEERS="${MIN_PEERS:-1}"
MAX_FINALITY_GAP="${MAX_FINALITY_GAP:-50}"
MIN_FREE_GB="${MIN_FREE_GB:-5}"

usage() {
  cat <<USAGE
usage: $0 [options]
  --rpc URL                 default $RPC
  --expected-chain NAME     default "$EXPECTED_CHAIN"
  --expected-genesis HASH   default $EXPECTED_GENESIS
  --expected-spec N         default $EXPECTED_SPEC
  --min-peers N             default $MIN_PEERS
  --max-finality-gap N      default $MAX_FINALITY_GAP
  --min-free-gb N           default $MIN_FREE_GB
USAGE
}
while [ $# -gt 0 ]; do
  case "$1" in
    --rpc) RPC="$2"; shift 2 ;;
    --expected-chain) EXPECTED_CHAIN="$2"; shift 2 ;;
    --expected-genesis) EXPECTED_GENESIS="$2"; shift 2 ;;
    --expected-spec) EXPECTED_SPEC="$2"; shift 2 ;;
    --min-peers) MIN_PEERS="$2"; shift 2 ;;
    --max-finality-gap) MAX_FINALITY_GAP="$2"; shift 2 ;;
    --min-free-gb) MIN_FREE_GB="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown arg: $1" >&2; usage; exit 2 ;;
  esac
done

rpc() {
  curl -fsS -m 8 -H 'content-type: application/json' \
    -d "{\"id\":1,\"jsonrpc\":\"2.0\",\"method\":\"$1\",\"params\":${2:-[]}}" "$RPC"
}
py() { python3 -c "$1"; }
fail=0
ok() { echo "PASS  $*"; }
bad() { echo "FAIL  $*"; fail=1; }

CHAIN="$(rpc system_chain | py 'import json,sys;print(json.load(sys.stdin)["result"])')"
[ "$CHAIN" = "$EXPECTED_CHAIN" ] && ok "chain $CHAIN" || bad "chain $CHAIN (expected $EXPECTED_CHAIN)"

GENESIS="$(rpc chain_getBlockHash '[0]' | py 'import json,sys;print(json.load(sys.stdin)["result"])')"
[ "$GENESIS" = "$EXPECTED_GENESIS" ] && ok "genesis $GENESIS" || bad "genesis $GENESIS (expected $EXPECTED_GENESIS)"

SPEC="$(rpc state_getRuntimeVersion | py 'import json,sys;print(json.load(sys.stdin)["result"]["specVersion"])')"
[ "$SPEC" = "$EXPECTED_SPEC" ] && ok "runtime spec $SPEC" || bad "runtime spec $SPEC (expected $EXPECTED_SPEC)"

HEALTH="$(rpc system_health)"
PEERS="$(echo "$HEALTH" | py 'import json,sys;print(json.load(sys.stdin)["result"]["peers"])')"
SYNC="$(echo "$HEALTH" | py 'import json,sys;print(json.load(sys.stdin)["result"]["isSyncing"])')"
[ "$PEERS" -ge "$MIN_PEERS" ] && ok "peers $PEERS" || bad "peers $PEERS (min $MIN_PEERS)"
[ "$SYNC" = "False" ] && ok "not syncing" || echo "WARN  isSyncing=$SYNC"

HEAD="$(rpc chain_getHeader | py 'import json,sys;print(int(json.load(sys.stdin)["result"]["number"],16))')"
FIN_HASH="$(rpc chain_getFinalizedHead | py 'import json,sys;print(json.load(sys.stdin)["result"])')"
FIN="$(rpc chain_getHeader "[\"$FIN_HASH\"]" | py 'import json,sys;print(int(json.load(sys.stdin)["result"]["number"],16))')"
GAP=$((HEAD - FIN))
[ "$HEAD" -gt 0 ] && ok "head $HEAD" || bad "head $HEAD"
[ "$FIN" -gt 0 ] && ok "finalized $FIN" || bad "finalized $FIN"
[ "$GAP" -le "$MAX_FINALITY_GAP" ] && ok "finality gap $GAP" || bad "finality gap $GAP (max $MAX_FINALITY_GAP)"

FREE_GB="$(df -Pk /var/lib 2>/dev/null | awk 'NR==2 {printf "%d", $4/1024/1024}')"
[ "${FREE_GB:-0}" -ge "$MIN_FREE_GB" ] && ok "free disk ${FREE_GB}G" || bad "free disk ${FREE_GB}G (min ${MIN_FREE_GB}G)"

exit "$fail"
