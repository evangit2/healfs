#!/usr/bin/env bash
set -euo pipefail

# healfs installer
# Usage: curl -fsSL https://raw.githubusercontent.com/evangit2/healfs/main/install.sh | bash
#        curl -fsSL ... | sudo bash   (for system-wide install)

REPO="evangit2/healfs"
BRANCH="main"
RAW="https://raw.githubusercontent.com/$REPO/$BRANCH"

echo "🏥 healfs installer"
echo "=================="
echo

# ── Requirements ──────────────────────────────────────

command -v mergerfs >/dev/null 2>&1 || {
    echo "❌ mergerfs not found. Install it first:"
    echo "   Ubuntu/Debian: sudo apt install mergerfs"
    echo "   Arch: sudo pacman -S mergerfs"
    echo "   Source: https://github.com/trapexit/mergerfs"
    exit 1
}

command -v systemctl >/dev/null 2>&1 || {
    echo "❌ systemd required. This tool manages systemd timers."
    exit 1
}

command -v curl >/dev/null 2>&1 || {
    echo "❌ curl required for downloads."
    exit 1
}

# ── Determine install location ───────────────────────

if [ "$(id -u)" -eq 0 ]; then
    INSTALL_DIR="/usr/local/bin"
else
    # Check if we can write to /usr/local/bin
    if [ -w /usr/local/bin ] 2>/dev/null; then
        INSTALL_DIR="/usr/local/bin"
    else
        echo "ℹ️  Need root for system install. Re-running with sudo..."
        exec sudo -E bash "$0" "$@"
    fi
fi

# ── Check existing install ────────────────────────────

if [ -f "$INSTALL_DIR/healfs" ]; then
    CURRENT=$("$INSTALL_DIR/healfs" --version 2>/dev/null || echo "unknown")
    echo "ℹ️  healfs already installed: $CURRENT at $INSTALL_DIR/healfs"
    echo "    To reinstall: healfs uninstall && curl ... | bash"
    echo "    To update:    healfs update"
    exit 0
fi

# ── Download ──────────────────────────────────────────

echo "🚀 Installing healfs to $INSTALL_DIR..."

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if ! curl -fsSL "$RAW/bin/healfs" -o "$TMP/healfs.new" 2>/dev/null; then
    echo "❌ Download failed. Check network or install manually:"
    echo "   git clone https://github.com/$REPO"
    exit 1
fi

# Validate
if ! grep -q 'HEALFS_VERSION=' "$TMP/healfs.new" 2>/dev/null; then
    echo "❌ Downloaded file doesn't look like healfs — aborted"
    exit 1
fi

chmod +x "$TMP/healfs.new"
mv "$TMP/healfs.new" "$INSTALL_DIR/healfs"
chown root:root "$INSTALL_DIR/healfs" 2>/dev/null || true
chmod 755 "$INSTALL_DIR/healfs"

echo "✅ Binary installed to $INSTALL_DIR/healfs"
echo

# ── Run healfs install ────────────────────────────────

echo "🔧 Running healfs install..."
healfs install

echo
echo "✅ healfs is installed and running!"
echo
echo "   healfs status    # Check pool health"
echo "   healfs logs      # Watch monitor logs"
echo "   healfs config    # Edit settings"
echo "   healfs check     # Run health check now"
echo
echo "The monitor checks every 5 minutes. Dead drives get fsck'd or ejected automatically."
