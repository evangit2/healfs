# healfs 🏥

Auto-healing [mergerfs](https://github.com/trapexit/mergerfs) pool monitor. Detects dead drives, recovers or ejects them, fixes permission drift, restarts NFS, and optionally triggers your *arr stack to re-download missing media.

## Quick Start

```bash
curl -fsSL https://raw.githubusercontent.com/evangit2/healfs/main/install.sh | sudo bash
```

**For AI agents** (Hermes, Claude Code, etc.) — paste this context block into your agent's memory, skill file, or `.cursorrules` so it knows how healfs works without reading the source:

```
healfs — mergerfs pool auto-healer (github.com/evangit2/healfs)
Binary: /usr/local/bin/healfs | Config: /etc/healfs/healfs.conf | Log: /var/log/healfs.log
Monitor: /usr/local/lib/healfs/monitor.sh | Timer: healfs-monitor.timer (every 5 min)
Detects pool from mergerfs-pool.service ExecStart, /etc/fstab, or active fuse.mergerfs mount.
Extracts colon-separated drive list + mount point automatically.
Health check: touches .healfs_test on each drive → if unwritable: fsck -y, remount, re-test.
fsck fail or can't unmount → sed drive out of mergerfs-pool.service, daemon-reload, restart pool + NFS.
Drops flag file at $POOL_MOUNT/.healfs_drive_ejected for media server companion script.
Permission fix: find -maxdepth 3 ! -perm -g=r → chmod g+r (first 5 min of each hour).
Commands: install|status|check|recover <drive>|eject <drive>|logs|config|update|uninstall
Bare path arg auto-detects: /mnt/sdX → recover, /mnt/storage → status.
Config keys: POOL_MOUNT, DRIVES, CHECK_INTERVAL, MIN_FREE_SPACE, FIX_PERMISSIONS, AUTO_FSCK, MANAGE_NFS, MEDIA_FLAG_ENABLED, MEDIA_FLAG_PATH.
No hot-reload: systemctl restart healfs-monitor.timer after config edits.
```

## What It Does

Every 5 minutes, healfs checks every drive in your mergerfs pool:

1. **Writability test** — touches a temp file on each drive
2. **Dead drive detected** — attempts `fsck` recovery automatically
3. **fsck fails** — ejects the drive from the pool config, restarts mergerfs + NFS
4. **Permission drift** — fixes files that lost group-read permissions
5. **Media flag** — drops a flag file so your media server knows to rescan

## CLI

| Command | Description |
|---------|-------------|
| `healfs install` | Auto-detect pool, install systemd timer, enable |
| `healfs status` | Show pool health, drives, last check |
| `healfs check` | Run one-shot health check now |
| `healfs recover <drive>` | Manually fsck + re-add a drive |
| `healfs eject <drive>` | Remove a drive from the pool |
| `healfs logs` | Tail monitor logs |
| `healfs config` | Edit configuration |
| `healfs update` | Self-update from latest GitHub release |
| `healfs uninstall` | Remove healfs completely |
| `healfs /mnt/sdX` | Bare path — auto-detects recover vs status |

## How It Works

healfs detects your mergerfs pool configuration by reading:
- `/etc/systemd/system/mergerfs-pool.service` (ExecStart line)
- `/etc/fstab` mergerfs entries
- Active `fuse.mergerfs` mounts

It extracts the mount point and member drives automatically — zero config needed for standard setups.

### Recovery Flow

```
Drive becomes read-only or unresponsive
  → healfs detects write failure
  → Attempts fsck -y on the block device
  → If fsck succeeds: drive stays in pool
  → If fsck fails: drive ejected from mergerfs-pool.service
  → Pool restarted, NFS restarted
  → Flag file dropped at $POOL_MOUNT/.healfs_drive_ejected
  → Media server companion script picks up flag
  → Sonarr/Radarr triggered to refresh + search missing
```

### Media Server Integration

healfs runs on your **storage server**. The companion script `hooks/media-server-monitor.sh` runs on your **media server** (or any NFS client). It:

- Watches for the drive-ejected flag file over NFS
- Triggers Sonarr/Radarr library refresh + missing search
- Monitors NFS mount health and auto-remounts if stale
- Restarts Jellyfin if it's accumulating errors

To set up on your media server:

```bash
# Copy the hook to your media server
scp hooks/media-server-monitor.sh media-server:/usr/local/bin/healfs-media

# Add to crontab on media server
echo "*/5 * * * * /usr/local/bin/healfs-media" | crontab -

# Or create a systemd timer
```

## Requirements

- Linux with systemd
- mergerfs already configured and mounted
- `curl`, standard POSIX tools
- Root access for install (auto-elevates via sudo)

## Configuration

Config is auto-generated at `/etc/healfs/healfs.conf` during install:

```bash
POOL_MOUNT="/mnt/storage"
DRIVES="/mnt/sda /mnt/sdc /mnt/sdd ..."

CHECK_INTERVAL=5        # minutes
MIN_FREE_SPACE=10       # GB, for mfs policy
FIX_PERMISSIONS=true
AUTO_FSCK=true
MANAGE_NFS=true
MEDIA_FLAG_ENABLED=true
```

Edit with `healfs config`, then restart the timer:

```bash
systemctl restart healfs-monitor.timer
```

## Install From Source

```bash
git clone https://github.com/evangit2/healfs.git
cd healfs
sudo install -m 755 bin/healfs /usr/local/bin/healfs
sudo healfs install
```

## License

MIT
