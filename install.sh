#!/bin/bash

# ============================================================
# CloudPanel Backup Script - Installer
# GitHub: https://github.com/imron-malee/clp-backup
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_PATH="/usr/local/bin/clp-backup.sh"
CONFIG_PATH="/etc/clp-backup.conf"

echo "============================================"
echo " CloudPanel Backup Script - Installer"
echo "============================================"

# Check root
if [ "$EUID" -ne 0 ]; then
  echo "ERROR: Please run as root"
  exit 1
fi

# Copy script
echo "Installing script to $INSTALL_PATH ..."
cp "$SCRIPT_DIR/clp-backup.sh" "$INSTALL_PATH"
chmod +x "$INSTALL_PATH"
echo "Done."

# Copy config
if [ ! -f "$CONFIG_PATH" ]; then
  echo "Creating config file at $CONFIG_PATH ..."
  cp "$SCRIPT_DIR/clp-backup.conf.example" "$CONFIG_PATH"
  echo "Done."
else
  echo "Config file already exists, skipping: $CONFIG_PATH"
fi

echo ""
echo "============================================"
echo " Installation complete!"
echo "============================================"
echo ""
echo "Next steps:"
echo "  1. Edit config:    nano $CONFIG_PATH"
echo "  2. Setup rclone:   rclone config"
echo "  3. Test run:       bash $INSTALL_PATH"
echo "  4. Add cron:       crontab -e"
echo "     Example (every 14 days at 02:00):"
echo "     0 2 1,15 * * $INSTALL_PATH"
echo ""