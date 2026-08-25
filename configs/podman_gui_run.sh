#!/bin/bash
# ==============================================================================
# podman_gui_run.sh
# Example script to run 3D GUI apps (like ROS2 RViz/Gazebo) inside Podman,
# ensuring they render correctly over the headless Sunshine stream.
# ==============================================================================

PODMAN_RUN_OPTS=(
    -it
    --rm 
    --name ros2-gui-container
    --net=host 
    -e DISPLAY=$DISPLAY 
    -v /tmp/.X11-unix:/tmp/.X11-unix
    --security-opt label=type:container_runtime_t 
    --userns=keep-id --user $(id -u):$(id -g)
    --group-add keep-groups
    
    # -------------------------------------------------------------
    # GPU CONFIGURATION
    # -------------------------------------------------------------
    # Use 'all' for general usage.
    # We used 'nvidia.com/gpu=1' specifically to force rendering on
    # our primary 3D GPU (e.g., RTX 4070 Ti) instead of the encoder GPU (GTX 1050).
    --device nvidia.com/gpu=all
    -e NVIDIA_DRIVER_CAPABILITIES=graphics,display,utility
    
    # Required for VirtualGL off-screen rendering
    -e VGL_DISPLAY=egl
)

# ------------------------------------------------------------------------------
# VIRTUAL MONITOR IPC FIX (Qt rendering bug)
# ------------------------------------------------------------------------------
# If a 3D app (like Gazebo/RViz) renders as an invisible 1x1 pixel window,
# it is because Qt's MIT-SHM (Shared Memory) fails across the container IPC boundary.
# We dynamically check if the current display is our 'sunshine-dummy' virtual monitor.
# If so, we inject options to share the host's IPC namespace and disable MIT-SHM.
if pgrep -f "Xorg $DISPLAY.*sunshine-dummy" > /dev/null; then
    echo "[Info] Sunshine Virtual Monitor detected: Injecting X11 IPC and Qt MIT-SHM fixes."
    PODMAN_RUN_OPTS+=( --ipc=host -e QT_X11_NO_MITSHM=1 )
fi

# Run the container
echo "Running Podman with options: ${PODMAN_RUN_OPTS[@]}"
# Example execution (replace 'ubuntu:latest' with your ROS2 image)
podman run "${PODMAN_RUN_OPTS[@]}" ubuntu:latest /bin/bash
