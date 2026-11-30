#!/usr/bin/env bash
# Restore a previous coco-node binary + unit from install-node.sh's backup.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
BACKUP=""
while [ $# -gt 0 ]; do
  case "$1" in
    --backup-dir) BACKUP="$2"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done
[ -n "$BACKUP" ] || { echo "usage: $0 --backup-dir /root/backups/coco-node-install-..." >&2; exit 2; }
[ "$(id -u)" = "0" ] || { echo "run as root" >&2; exit 1; }
[ -f "$BACKUP/coco-node.previous" ] || { echo "missing $BACKUP/coco-node.previous" >&2; exit 1; }
[ -f "$BACKUP/coco-node.service.previous" ] || { echo "missing $BACKUP/coco-node.service.previous" >&2; exit 1; }
install -m 0755 "$BACKUP/coco-node.previous" /usr/local/bin/coco-node
install -m 0644 "$BACKUP/coco-node.service.previous" /etc/systemd/system/coco-node.service
systemctl daemon-reload
systemctl restart coco-node
sleep 5
systemctl is-active coco-node
"$(cd "$(dirname "$0")" && pwd)/healthcheck.sh" --rpc http://127.0.0.1:9944 || true
