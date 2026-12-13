#!/bin/bash
set -euo pipefail
umask 077
cd "$HOME/homelab-adventures-g"
exec 9>backup.lock
flock -n 9
unit=homelab-adventures.service
test -s world/level.dat
(( $(df -B1 --output=avail . | tail -1) > $(du -sb world config | awk '{s+=$1} END {print s}') + 6*1024**3 )) || { echo 'Not enough space for backup'; exit 1; }
mkdir -p backups
name="backups/g-$(date -u +%Y%m%dT%H%M%SZ).tar.gz"
if systemctl --user is-active --quiet "$unit"; then
    systemctl --user stop "$unit"
    trap 'systemctl --user start "$unit"' EXIT
fi
flock -n service.lock tar -czf "$name.partial" world config whitelist.json server.properties server.lock
tar -tzf "$name.partial" >/dev/null
mv "$name.partial" "$name"
sha256sum "$name"
