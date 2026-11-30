#!/usr/bin/env bash
# ExecStartPre port guard. Fails if the configured ports are already in use.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
P2P=30333
RPC=9944
while [ $# -gt 0 ]; do
  case "$1" in
    --p2p) P2P="$2"; shift 2 ;;
    --rpc) RPC="$2"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done
check() {
  local port="$1" pids
  pids="$(ss -lntp "sport = :$port" 2>/dev/null | awk 'NR>1 {print $NF}' | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u || true)"
  if [ -n "$pids" ]; then
    echo "port $port already in use:" >&2
    for p in $pids; do echo "  pid $p: $(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null || true)" >&2; done
    return 1
  fi
}
check "$P2P"
check "$RPC"
exit 0
