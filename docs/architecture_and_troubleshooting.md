# Advanced Architecture & Troubleshooting Guide

This document is a technical deep dive into the architecture of the Headless Linux Remote Desktop setup. It explains the dual-GPU pipeline, how VirtualGL is routed from inside a Podman container, and chronicles the critical troubleshooting steps required to make the entire stack function seamlessly.

## 1. Dual-GPU Pipeline Architecture (Optional)
This setup allows you to leverage multiple NVIDIA GPUs to separate heavy 3D rendering workloads from video encoding workloads. For instance, you could dedicate one GPU purely for AI tasks and another for headless GUI and streaming, or use both for containerized rendering.

- **Primary GPU (e.g., GPU 0)**: Can be dedicated to heavy compute tasks, AI models, or primary 3D rendering.
- **Secondary GPU (e.g., GPU 1)**: Dedicated to maintaining the headless GUI (X11 Dummy Display) and encoding the video stream via NVENC.

### The Data Flow (Containerized 3D Offloading)
If you run a containerized 3D application (like ROS 2 RViz or Gazebo) and point VirtualGL to a specific GPU, the pipeline works as follows:
1. **Container Rendering Request**: An application inside the Podman container requests an OpenGL render.
2. **VirtualGL Interception**: `vglrun` intercepts the GLX commands and redirects them to the designated hardware GPU via EGL (e.g., `/dev/dri/renderD128`).
3. **Hardware Rendering**: The designated GPU computes the 3D frames.
4. **Frame Readback**: VirtualGL reads the rendered 2D pixels back from the rendering GPU's VRAM and draws them onto the virtual X11 server (`DISPLAY=:99`), which is hosted on the secondary GPU.
5. **Video Capture & Encoding**: Sunshine captures the entire `:99` display and sends the frames to the secondary GPU's NVENC hardware encoder for H.264/HEVC compression.
6. **Streaming**: The encoded stream is sent to the Moonlight client with minimal latency.

## 2. Podman Container Configuration (CDI)
To allow a rootless Podman container to access the host's NVIDIA GPUs and execute EGL rendering, the Container Device Interface (CDI) must be properly configured.

### Required Host Permissions
The user running the rootless container must be granted permissions to access the DRM render nodes:
```bash
sudo usermod -aG render $USER
sudo usermod -aG video $USER
```

### CDI Configuration Troubleshooting
When the NVIDIA driver on the host updates, the paths to the shared libraries (e.g., `libEGL_nvidia.so.580.x`) change. However, the existing `/etc/cdi/nvidia.yaml` maintains hardcoded static paths, causing the container to crash with a `cannot stat ... No such file or directory` error.

**Fix**: Regenerate the CDI configuration after every driver update.
```bash
sudo nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml
```

**Podman CDI Version Compatibility**: 
Newer versions of `nvidia-ctk` generate a `cdiVersion: 0.7.0` YAML containing the `additionalGids` field. Older versions of Podman (prior to 5.1.0) and `crun` will fail to parse this field, resulting in `unresolvable CDI devices nvidia.com/gpu=1`. 
To fix this for older Podman instances, manually edit `/etc/cdi/nvidia.yaml`:
- Change `cdiVersion` to `"0.5.0"`.
- Delete the entire `additionalGids` block.

### Container Environment Injection
To ensure the container can leverage OpenGL, the following arguments are required during `podman run`:
```bash
--device nvidia.com/gpu=1  # Or 'all' depending on desired GPU routing
-e NVIDIA_DRIVER_CAPABILITIES=graphics,display,utility
-e VGL_DISPLAY=egl
```
*Note: `NVIDIA_DRIVER_CAPABILITIES` defaults to `compute,utility`. You must explicitly specify `graphics,display` to expose OpenGL/EGL libraries into the container.*

## 3. Host Architecture & Troubleshooting

### X11 DBus and xdg-desktop-portal Timeout
When forcibly starting a headless Xorg session and MATE desktop via a background `systemd` service (`sunshine-xorg.service`), the system's DBus is completely unaware of the active graphical session.
Consequently, when a GUI app is launched, `xdg-desktop-portal` attempts to connect to the session bus to retrieve themes and fonts, hangs for 25+ seconds, and eventually times out.

**Fix**: Explicitly synchronize the session variables immediately after launching the desktop environment. In `start-sunshine-x.sh`, we added:
```bash
dbus-update-activation-environment --systemd DISPLAY XAUTHORITY XDG_SESSION_TYPE XDG_CURRENT_DESKTOP
```

### Browser Hardware Acceleration (DRM Modesetting)
By default, running modern Chromium-based browsers (Brave, Chrome) within the headless dummy session results in a crash (`MESA-LOADER: failed to open dri`) or forces the browser into sluggish software rendering (requiring `--disable-gpu`).

**Root Cause**: The NVIDIA driver is loaded, but the Kernel DRM Modesetting is disabled by default, preventing EGL applications in the user space from accessing the `/dev/dri/renderD*` devices correctly.
**Fix**: Append `nvidia-drm.modeset=1` to the kernel boot parameters (`/etc/default/grub`), update GRUB, and reboot.

### GTX 1050 (Pascal) NVENC Crashing
When dedicating an older Pascal architecture GPU (GTX 1050) strictly for NVENC video encoding, Sunshine will crash with the error: `Multiple reference frames are not supported`.

**Root Cause**: Sunshine's FFmpeg implementation requests multiple reference frames (B-frames) by default (`refs > 0`). Pascal NVENC hardware lacks support for this configuration.
**Fix**: Sunshine must be compiled from source. In `src/video.cpp`, force the reference frames to `AUTO` (0) and disable B-frames:
```cpp
ctx->refs = 0;
// And in the options array:
{"bf"s, 0},
{"b_ref_mode"s, 0}
```

### Source Build Capabilities (Cannot Create Capture Session)
When building Sunshine from source via `make install` to apply the aforementioned Pascal patch, the binary does not receive the Linux Capabilities granted by the official `.deb` installer.
Running Sunshine will result in: `Cannot create capture session: the display server is in modeset`.

**Fix**: Manually grant the DRM KMS capture and process priority capabilities to the binary:
```bash
sudo setcap cap_sys_admin,cap_sys_nice+p /usr/local/bin/sunshine
```
