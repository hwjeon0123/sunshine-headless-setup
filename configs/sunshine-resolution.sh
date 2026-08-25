#!/bin/bash
# Sunshine Dynamic Resolution Script
# This script is triggered by Sunshine's prep-cmd when a client connects.
# It reads the $SUNSHINE_CLIENT_WIDTH and $SUNSHINE_CLIENT_HEIGHT environment variables
# and adjusts the virtual X11 display resolution accordingly.

if [ -z "$SUNSHINE_CLIENT_WIDTH" ] || [ -z "$SUNSHINE_CLIENT_HEIGHT" ]; then
    echo "Error: Resolution variables not found."
    exit 1
fi

export DISPLAY=:99
TARGET_RES="${SUNSHINE_CLIENT_WIDTH}x${SUNSHINE_CLIENT_HEIGHT}_60.00"

# Find if mode exists, if not, create it using cvt
if ! xrandr | grep -q "$TARGET_RES"; then
    MODE_LINE=$(cvt $SUNSHINE_CLIENT_WIDTH $SUNSHINE_CLIENT_HEIGHT 60 | grep Modeline | cut -d ' ' -f 3-)
    xrandr --newmode "$TARGET_RES" $MODE_LINE
    xrandr --addmode DFP-0 "$TARGET_RES"
fi

# Apply the resolution
xrandr --output DFP-0 --mode "$TARGET_RES"
