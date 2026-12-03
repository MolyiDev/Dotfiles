#!/usr/bin/env bash
# Back up ~/.claude, ActivityWatch, project .env and tools/, ~/.zshenv.local to /mnt/HDD, then mirror /mnt/HDD (project assets, asset library, backups) to /mnt/HDD2
set -euo pipefail
SRC=/mnt/HDD DST=/mnt/HDD2
trap 'notify-send -u critical "HDD mirror failed" "journalctl --user -u hdd-mirror" 2>/dev/null || true' ERR

# Both disks mounted, or rsync fills the bare mountpoint on the SSD
mountpoint -q "$SRC" && mountpoint -q "$DST"

# ~/.claude: no --delete, so transcripts Claude Code prunes after 30 days stay here
# Skips the login token and regenerated/runtime state; exit 24 = file vanished mid-copy
mkdir -p "$SRC/Backups/claude"
rsync -aHX \
    --exclude=/.credentials.json --exclude=/cache/ --exclude=/shell-snapshots/ \
    --exclude=/session-env/ --exclude=/telemetry/ --exclude=/statsig/ \
    --exclude=/daemon/ --exclude='/daemon.*' --exclude='*.lock' --exclude=/tasks/ \
    "$HOME/.claude/" "$SRC/Backups/claude/" || [ $? = 24 ]

# ActivityWatch: sqlite .backup is consistent while aw-server writes; rollback journal, so wait out its write locks
aw="$SRC/Backups/activitywatch"
mkdir -p "$aw"
sqlite3 -readonly -cmd '.timeout 60000' "$HOME/.local/share/activitywatch/aw-server-rust/sqlite.db" ".backup '$aw/sqlite.db.tmp'"
mv "$aw/sqlite.db.tmp" "$aw/sqlite.db"
cp -a "$HOME/.local/share/activitywatch/aw-server-rust/device_id" "$HOME/.config/activitywatch/aw-server-rust/config.toml" "$aw/"

# Project secrets (.env, .dev.vars), same layout as ~/Projects; -x skips the bind-mounted asset dirs
install -d -m 700 "$SRC/Backups/env"
rsync -aHXx --chmod=go-rwx --prune-empty-dirs --exclude=node_modules/ --exclude=.git/ \
    --include='*/' --include='.env' --include='.env.*' --include='.dev.vars' --include='.dev.vars.*' --include='*.env' \
    --exclude='*' "$HOME/Projects/" "$SRC/Backups/env/"

# Each project's tools/ folder, same layout as ~/Projects
rsync -aHXx --prune-empty-dirs --exclude=__pycache__/ --exclude=node_modules/ \
    --include='/*/' --include='/*/tools/***' --exclude='*' "$HOME/Projects/" "$SRC/Backups/tools/"

# Shell secrets
install -d -m 700 "$SRC/Backups/home"
cp -a "$HOME/.zshenv.local" "$SRC/Backups/home/"

day=$(date +%F)
for dir in Projects Assets Backups; do
    # An empty source would --delete the whole mirror
    [ -n "$(ls -A "$SRC/$dir")" ]
    # Deleted/overwritten files go to .deleted/<day> instead of vanishing
    rsync -aHX --delete --backup --backup-dir="$DST/.deleted/$day/$dir" "$SRC/$dir/" "$DST/$dir/"
done

# Keep .deleted for 30 days
mkdir -p "$DST/.deleted"
find "$DST/.deleted" -mindepth 1 -maxdepth 1 -type d -mtime +30 -exec rm -rf {} +
