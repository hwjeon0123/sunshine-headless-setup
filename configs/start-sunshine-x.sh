#!/bin/bash
# ==============================================================================
# start-sunshine-x.sh
# Initializes the MATE desktop session for the headless virtual monitor.
# ==============================================================================

# 1. Define Desktop Environment Variables
export XDG_SESSION_TYPE=x11
export XDG_CURRENT_DESKTOP=MATE
export XDG_SESSION_DESKTOP=mate

# 2. Setup DBUS for user-level services
if [ -z "$DBUS_SESSION_BUS_ADDRESS" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"
fi

# 3. Import Environment Variables into systemd and DBUS
# This is crucial for fixing the 120-second timeout bug with fcitx5/xdg-desktop-portal
# which occurs because background services don't know we forced a MATE session.
systemctl --user import-environment XDG_SESSION_TYPE XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP DISPLAY
dbus-update-activation-environment --systemd XDG_SESSION_TYPE XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP DISPLAY

# 4. Start the Desktop Environment
# We use MATE because it is lightweight and doesn't rely on GDM/Wayland constraints,
# making it perfect for headless NVIDIA virtual monitors.
exec /etc/X11/Xsession mate-session
