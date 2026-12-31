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
OUTPUT=$(xrandr | awk '/ connected/{print $1; exit}')
if [ -z "$OUTPUT" ]; then
    OUTPUT="DFP-0"
fi

BASE_RES="${SUNSHINE_CLIENT_WIDTH}x${SUNSHINE_CLIENT_HEIGHT}"
if xrandr | grep -qE "^[[:space:]]+${BASE_RES}[[:space:]]"; then
    xrandr --output "$OUTPUT" --mode "$BASE_RES"
    exit 0
fi

TARGET_RES="${BASE_RES}_60.00"
if ! xrandr | grep -q "$TARGET_RES"; then
    MODE_LINE=$(cvt -r "$SUNSHINE_CLIENT_WIDTH" "$SUNSHINE_CLIENT_HEIGHT" 60 | grep Modeline | cut -d ' ' -f 3-)
    xrandr --newmode "$TARGET_RES" $MODE_LINE
    xrandr --addmode "$OUTPUT" "$TARGET_RES"
fi

xrandr --output "$OUTPUT" --mode "$TARGET_RES"
