#!/usr/bin/env bash
# media-server-monitor.sh
# Companion script for healfs — runs on the MEDIA server (NFS client)
# Watches for drive-ejected flags and triggers *arr refreshes
#
# Install on media server:
#   sudo install -m 755 hooks/media-server-monitor.sh /usr/local/bin/healfs-media
#   echo "*/5 * * * * /usr/local/bin/healfs-media" | sudo crontab -

set -euo pipefail

CONFIG="${HEALFS_CONFIG:-/etc/healfs/healfs.conf}"
[ -f "$CONFIG" ] && source "$CONFIG"

# Defaults
NFS_MOUNT="${NFS_MOUNT:-/mnt/storage}"
FLAG_FILE="${FLAG_FILE:-$NFS_MOUNT/.healfs_drive_ejected}"
LOG="${HEALFS_LOG:-/var/log/healfs-media.log}"

touch "$LOG" 2>/dev/null || LOG="/tmp/healfs-media.log"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $1" | tee -a "$LOG" >/dev/null
}

# ── Check for drive ejected flag ─────────────────────

if [ -f "$FLAG_FILE" ]; then
    log "Drive ejection flag detected — triggering media refresh"
    rm -f "$FLAG_FILE"

    # Sonarr: refresh all series, then search missing
    if [ -n "${SONARR_URL:-}" ] && [ -n "${SONARR_API_KEY:-}" ]; then
        log "Triggering Sonarr refresh..."
        curl -s -m 30 -X POST "$SONARR_URL/command?apikey=$SONARR_API_KEY" \
            -H "Content-Type: application/json" \
            -d '{"name": "RefreshSeries"}' >/dev/null 2>&1 || true

        # After refresh settles, search for missing episodes
        (
            sleep 120
            log "Triggering Sonarr missing search..."
            curl -s -m 30 -X POST "$SONARR_URL/command?apikey=$SONARR_API_KEY" \
                -H "Content-Type: application/json" \
                -d '{"name": "MissingEpisodeSearch"}' >/dev/null 2>&1 || true
        ) &
    fi

    # Radarr: refresh all movies, then search missing
    if [ -n "${RADARR_URL:-}" ] && [ -n "${RADARR_API_KEY:-}" ]; then
        log "Triggering Radarr refresh..."
        curl -s -m 30 -X POST "$RADARR_URL/command?apikey=$RADARR_API_KEY" \
            -H "Content-Type: application/json" \
            -d '{"name": "RefreshMovie"}' >/dev/null 2>&1 || true

        # After refresh settles, search for missing movies
        (
            sleep 120
            log "Triggering Radarr missing search..."
            curl -s -m 30 -X POST "$RADARR_URL/command?apikey=$RADARR_API_KEY" \
                -H "Content-Type: application/json" \
                -d '{"name": "MoviesSearch", "movieIds": []}' >/dev/null 2>&1 || true
        ) &
    fi
fi

# ── NFS health check ─────────────────────────────────

if ! touch "$NFS_MOUNT/.healfs_test" 2>/dev/null; then
    log "NFS mount broken — attempting remount"
    umount -l "$NFS_MOUNT" 2>/dev/null || true
    sleep 1

    # Try to remount using fstab entry
    if mount "$NFS_MOUNT" 2>/dev/null; then
        log "NFS remounted successfully"
    else
        log "NFS remount failed — server may be down"
        exit 0
    fi
else
    rm -f "$NFS_MOUNT/.healfs_test"
fi

# ── Jellyfin error check ─────────────────────────────

if systemctl is-active jellyfin >/dev/null 2>&1; then
    recent_errors=$(journalctl -u jellyfin --since '5 minutes ago' --no-pager 2>/dev/null | \
        grep -cE 'ERR|Fatal player error' || true)
    recent_errors=${recent_errors:-0}
    if [ "$recent_errors" -gt 5 ]; then
        log "Jellyfin has $recent_errors recent errors — restarting"
        systemctl restart jellyfin
    fi
fi
