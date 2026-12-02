#!/usr/bin/env bash
# Runtime health summary for a CoCo node.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
RPC="${RPC:-http://127.0.0.1:9944}"
EXPECTED_SPEC="${EXPECTED_SPEC:-111}"
MAX_FINALITY_GAP="${MAX_FINALITY_GAP:-50}"
while [ $# -gt 0 ]; do
  case "$1" in
    --rpc) RPC="$2"; shift 2 ;;
    --expected-spec) EXPECTED_SPEC="$2"; shift 2 ;;
    --max-finality-gap) MAX_FINALITY_GAP="$2"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done
rpc() { curl -fsS -m 8 -H 'content-type: application/json' -d "{\"id\":1,\"jsonrpc\":\"2.0\",\"method\":\"$1\",\"params\":${2:-[]}}" "$RPC"; }
py() { python3 -c "$1"; }
HEALTH="$(rpc system_health)"
HEAD="$(rpc chain_getHeader | py 'import json,sys;print(int(json.load(sys.stdin)["result"]["number"],16))')"
FIN_HASH="$(rpc chain_getFinalizedHead | py 'import json,sys;print(json.load(sys.stdin)["result"])')"
FIN="$(rpc chain_getHeader "[\"$FIN_HASH\"]" | py 'import json,sys;print(int(json.load(sys.stdin)["result"]["number"],16))')"
SPEC="$(rpc state_getRuntimeVersion | py 'import json,sys;print(json.load(sys.stdin)["result"]["specVersion"])')"
CHAIN="$(rpc system_chain | py 'import json,sys;print(json.load(sys.stdin)["result"])')"
PEERS="$(echo "$HEALTH" | py 'import json,sys;print(json.load(sys.stdin)["result"]["peers"])')"
SYNC="$(echo "$HEALTH" | py 'import json,sys;print(json.load(sys.stdin)["result"]["isSyncing"])')"
GAP=$((HEAD - FIN))
echo "chain=$CHAIN spec=$SPEC head=$HEAD finalized=$FIN gap=$GAP peers=$PEERS syncing=$SYNC"
if [ "$SPEC" != "$EXPECTED_SPEC" ]; then echo "ERROR: spec $SPEC != $EXPECTED_SPEC" >&2; exit 1; fi
if [ "$PEERS" -lt 1 ]; then echo "ERROR: no peers" >&2; exit 1; fi
if [ "$GAP" -gt "$MAX_FINALITY_GAP" ]; then echo "ERROR: finality gap $GAP > $MAX_FINALITY_GAP" >&2; exit 1; fi
if systemctl list-unit-files coco-node.service >/dev/null 2>&1; then systemctl is-active coco-node; fi
