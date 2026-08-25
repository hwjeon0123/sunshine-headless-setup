# Sunshine Headless Multi-GPU Setup

Configuration files for a headless Linux remote desktop using NVIDIA GPUs, VirtualGL, and Sunshine. This setup is specifically configured for running 3D applications (e.g., ROS 2 RViz, Gazebo) in Podman containers.

## Limitations & Prerequisites

### NVIDIA Exclusive
This setup is **strictly designed for NVIDIA GPUs**. It heavily relies on the proprietary NVIDIA driver (`sunshine-dummy.conf` Xorg bindings) and the NVENC hardware video encoder. 
- AMD or Intel GPUs are **not supported** by this repository (they require different drivers and AMF/QSV configurations).
- The `install.sh` script will automatically abort if an NVIDIA GPU is not detected via `lspci`.

### Single-User Environment Only
This repository is designed for a **single-user personal server environment**. If you intend to deploy this on a multi-user system, be aware of the following architectural limitations:
- **System-Wide X11 Service**: `sunshine-xorg.service` runs as a global systemd daemon but executes under a specific user. The virtual monitor (`DISPLAY=:99`) is owned exclusively by this user.
- **Port Conflicts**: Sunshine binds to default ports (e.g., 47990). Concurrent instances by different users will cause port collisions.
- **GPU Allocation**: The dummy Xorg configuration initializes a single display server. Concurrent virtual X servers (e.g., `:99` and `:100`) require parameterized systemd templates (`@.service`) and distinct VRAM management.

## Architecture
- **X11 Dummy Display**: Uses `sunshine-dummy.conf` and a dummy EDID to create an Xorg session (`:99`) without a physical monitor.
- **VirtualGL**: Routes 3D OpenGL calls from containers to the host GPU (EGL/GLX).
- **Sunshine (NVENC)**: Captures the `:99` display and encodes the video stream using NVIDIA hardware encoding.
- **MATE Desktop**: A lightweight X11 desktop environment started via `xinit` without a display manager.

## Included Fixes
- **Systemd Working Directory**: Sets `WorkingDirectory=/home/user` in the service file to prevent terminals and screenshot tools from defaulting to `/`.
- **DBus Environment Sync**: Imports `XDG_SESSION_TYPE` and `XDG_CURRENT_DESKTOP` to `systemd` and `dbus` in `start-sunshine-x.sh` to prevent `xdg-desktop-portal` timeouts (e.g., 120-second hang when starting fcitx5).
- **Podman IPC & Shared Memory**: Dynamically adds `--ipc=host` and `QT_X11_NO_MITSHM=1` in `podman_gui_run.sh` to prevent Qt-based 3D apps from rendering as 1x1 pixels over the dummy X11 socket.
- **Dynamic Resolution**: `sunshine-resolution.sh` reads `$SUNSHINE_CLIENT_WIDTH` and `$SUNSHINE_CLIENT_HEIGHT` to adjust the X11 resolution via `xrandr` upon client connection.

## Multi-GPU Configurations
If you have a dual-GPU setup, you can dedicate one GPU to heavy 3D rendering and another solely to NVENC video encoding. 

*(Note: These options are commented out by default in the config files to ensure compatibility for single-GPU users. Uncomment them if you have multiple GPUs.)*

- `sunshine-dummy.conf` targets a specific GPU via `BusID "PCI:2:0:0"`.
  - *Note: Find the GPU BusID using `lspci | grep VGA`. The `lspci` output is in hexadecimal (e.g., `02:00.0`), but `xorg.conf` requires decimal format (e.g., `PCI:2:0:0`).*
- `sunshine.conf` sets `adapter_name = /dev/dri/card2` to bind Sunshine to the specific encoding GPU.
  - *Note: Map your GPU's PCI address to a DRM card device by listing the symlinks: `ls -l /dev/dri/by-path/`.*
- `podman_gui_run.sh` can pass a specific GPU ID (e.g., `--device nvidia.com/gpu=0`) to force containerized applications to render on the primary rendering GPU.

### Pascal NVENC Compatibility Patch
The default Sunshine/FFmpeg implementation requests multiple reference frames (B-frames), which the GTX 1050 (Pascal) NVENC hardware does not support, causing encoding crashes.
To fix this, Sunshine must be built from source with the following patch in `src/video.cpp`:
- Set `ctx->refs = 0;`
- Set `{"b_ref_mode"s, 0}`

**Crucial Note for Source Builds**: When building Sunshine from source (`sudo make install`), the binary loses the necessary kernel capabilities to capture the display (resulting in a `Cannot create capture session: the display server is in modeset` error). You MUST manually restore these permissions:
```bash
sudo setcap cap_sys_admin,cap_sys_nice+p /usr/local/bin/sunshine
```

*(Optional)* `nvidia-patch` can be applied to bypass the default 3-session NVENC limit on consumer GPUs, though it is not strictly required for a single Moonlight stream.

## Recommended System Settings
- **NVIDIA DRM Modesetting**: To ensure that web browsers (Chrome/Firefox) and EGL-based applications running in the container can fully utilize hardware acceleration without falling back to CPU rendering (or requiring `--disable-gpu`), the host system must have DRM modesetting enabled.
  - Check current status: `cat /sys/module/nvidia_drm/parameters/modeset` (should return `Y`).
  - If not enabled, append `nvidia-drm.modeset=1` to your kernel boot parameters (e.g., in `/etc/default/grub` under `GRUB_CMDLINE_LINUX_DEFAULT`) and update your bootloader.

## Installation
1. Run the installer script as root. The script will automatically detect your username (`$SUDO_USER`), deploy the system services, inject your username where required, and copy the Sunshine configurations to your home directory:
```bash
sudo ./install.sh
```
2. Ensure the MATE desktop is installed (`sudo apt install mate-desktop-environment`).
3. Disable the MATE screensaver globally to prevent headless session crashes:
```bash
gsettings set org.mate.screensaver idle-activation-enabled false
gsettings set org.mate.screensaver lock-enabled false
```
