#!/bin/bash
# ==============================================================================
# Sunshine Headless Setup Installer
# This script automatically installs the necessary system files and replaces
# the 'YOUR_USERNAME' placeholders with the user who executed the sudo command.
# ==============================================================================

echo "☀️ Sunshine Headless Setup Installer"
echo "======================================"

# 1. Check for root privileges
if [ "$EUID" -ne 0 ]; then
  echo "Error: Please run this script as root (sudo ./install.sh)"
  exit 1
fi

# 2. Check for NVIDIA GPU
if ! lspci | grep -i -E "VGA|3D" | grep -iq nvidia; then
  echo "Error: No NVIDIA GPU detected on this system."
  echo "This headless setup heavily relies on the proprietary NVIDIA driver and NVENC hardware encoder."
  echo "Installation aborted."
  exit 1
fi

# Detect the real user who ran 'sudo' and their home directory
REAL_USER=$SUDO_USER
if [ -z "$REAL_USER" ]; then
    REAL_USER=$(whoami)
fi
USER_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)

echo "Detected Target User: $REAL_USER"
echo "Detected Home Dir: $USER_HOME"
echo ""

echo "[1/5] Copying X11 Virtual Monitor configurations..."
cp configs/sunshine-dummy.conf /etc/X11/
cp configs/dummy_edid.bin /etc/X11/
chmod 644 /etc/X11/sunshine-dummy.conf
chmod 644 /etc/X11/dummy_edid.bin

echo "[2/5] Setting up Sunshine Startup Script..."
mkdir -p "$USER_HOME/.config/sunshine"
cp configs/start-sunshine-x.sh "$USER_HOME/.config/sunshine/"
chmod +x "$USER_HOME/.config/sunshine/start-sunshine-x.sh"
chown $REAL_USER:$REAL_USER "$USER_HOME/.config/sunshine/start-sunshine-x.sh"

echo "[3/5] Installing and Configuring Systemd Service..."
cp configs/sunshine-xorg.service /etc/systemd/system/
# Automatically replace YOUR_USERNAME with the actual username in the service file
sed -i "s/YOUR_USERNAME/$REAL_USER/g" /etc/systemd/system/sunshine-xorg.service
chmod 644 /etc/systemd/system/sunshine-xorg.service

echo "[4/5] Reloading systemd daemons..."
systemctl daemon-reload
systemctl enable sunshine-xorg.service

echo "[5/5] Preparing User-Level Sunshine Configurations..."
mkdir -p "$USER_HOME/.config/sunshine"
cp configs/sunshine.conf "$USER_HOME/.config/sunshine/"
cp configs/apps.json "$USER_HOME/.config/sunshine/"
cp configs/sunshine-resolution.sh "$USER_HOME/.config/sunshine/"
chmod +x "$USER_HOME/.config/sunshine/sunshine-resolution.sh"

# Automatically replace YOUR_USERNAME in the apps.json paths
sed -i "s/YOUR_USERNAME/$REAL_USER/g" "$USER_HOME/.config/sunshine/apps.json"

chown -R $REAL_USER:$REAL_USER "$USER_HOME/.config/sunshine"

echo ""
echo "✅ Installation Complete for user: $REAL_USER!"
echo "Run 'sudo systemctl start sunshine-xorg.service' to start the headless monitor."
