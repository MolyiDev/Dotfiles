#!/usr/bin/env bash
# Mirror /mnt/HDD (project assets, asset library) to /mnt/HDD2
set -euo pipefail
SRC=/mnt/HDD DST=/mnt/HDD2
trap 'notify-send -u critical "HDD mirror failed" "journalctl --user -u hdd-mirror" 2>/dev/null || true' ERR

# Both disks mounted, or rsync fills the bare mountpoint on the SSD
mountpoint -q "$SRC" && mountpoint -q "$DST"

day=$(date +%F)
for dir in Projects Assets; do
    # An empty source would --delete the whole mirror
    [ -n "$(ls -A "$SRC/$dir")" ]
    # Deleted/overwritten files go to .deleted/<day> instead of vanishing
    rsync -aHX --delete --backup --backup-dir="$DST/.deleted/$day/$dir" "$SRC/$dir/" "$DST/$dir/"
done

# Keep .deleted for 30 days
mkdir -p "$DST/.deleted"
find "$DST/.deleted" -mindepth 1 -maxdepth 1 -type d -mtime +30 -exec rm -rf {} +
