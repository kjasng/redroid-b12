# Local B-12-style Android 12

This is a Redroid AMD64 test image configured from the supplied B-12 observations.
It reproduces Android 12/API 31, the reported OPPO PFTM20 identity and fingerprint,
and a 1080x1920 display at 480 logical DPI / 30 FPS.

It is not a copy of BitBrowser's private image or OPPO ColorOS. Runtime hardware,
HALs, signing keys, security-patch level and CPU ABI remain those of Redroid.
The OPPO fingerprint is a test property override; it does not change the underlying
build or grant Google certification. `MT6833` and `rk30board` are not copied because
hardware properties affect HAL selection. RAM (4 GB) and CPU (6) are local budgets.

## Daily launcher and performance

### Windows control panel

Open `control-panel.cmd` or the desktop shortcut **Local B-12 Control Panel**.

- **Create**: requires a unique name and one complete SOCKS5 proxy URL,
  then prepares a separate Android container, proxy sidecar, persistent data
  volume and localhost ADB port. Names use lowercase letters, digits and hyphens.
  Use each device row's **Open**, **Config**, and **three-dot menu** controls.
  The Create dialog also has a **Profile** selector. Image definitions live in
  `profiles.json`; each device saves its selected profile independently. Older
  device records without a profile continue to use B-12.
  **Global C-14** uses Android 14 with Samsung SM-S906U1 identity and a physical
  1080 x 2340 / 450 DPI display. Source properties and image details are documented
  in `GLOBAL-C14.md`.
- **Open** (device row): starts Docker, waits for Android and the proxy, reconnects ADB,
  and opens just the scrcpy phone window (no command window), using a 720-pixel
  wide display with the profile's aspect ratio and AAC audio enabled.
- **Close viewer** (row menu): closes only this phone's scrcpy windows; Android and Docker
  keep running.
- **Shutdown device** (row menu or viewer toolbar): stops only that phone and its
  proxy, preserving data. Docker Desktop and other devices keep running.
- Each phone viewer opens a companion toolbar with **Install APK**, **Apps**,
  **Install Gmail**, **Install Chrome**, and **Shutdown device**. It follows the
  phone window, docked flush to its right edge at the same height, and closes when
  the viewer exits. It minimizes with the phone. Installation targets that phone.
- Closing the control panel itself leaves the phone and Docker running.
- **Delete machine** (row menu): after confirmation, removes the selected saved device's
  Android/proxy containers, persistent Android data, and device configuration.
  This also removes its installed apps and accounts. Docker must be available;
  the action starts Docker if needed. Other device data is preserved.
- **Config** (device row): one **Proxy** input accepts
  `socks5h://username:password@host:port` or `socks5h://host:port`.
  The app parses credentials, host and port automatically. Percent-encode special
  characters in credentials, such as `%40` for `@`. The URL is masked with a
  **Show proxy URL** checkbox. Save takes effect on the next Start.
- **Test proxy** (row menu): checks authentication and HTTPS connectivity, showing the exit IP.
- **Open Chrome** (row menu): opens the preinstalled Chrome browser. Chrome is included in
  the Docker image, including for fresh data volumes, with no Google sign-in
  required. The standalone x86_64 APK and verification details are in `apps/`.
- **Apps / Install APK** (row menu): opens a window for that device showing installed
  package IDs and System/Installed type. **Install APK...** installs a local APK;
  multiple selections must be the base and split APKs of a single application.
  **Install Chrome** uses the bundled APK without Play Store or account sign-in.
  **Install Gmail** installs the bundled Gmail APK on the selected device. After
  installation, select `com.google.android.gm` and click **Open selected** to set
  up your mail account.
  **Open selected** launches apps with launcher activities. Start the device first.
  Installation runs in the background and only affects the selected device.

Chrome startup compatibility: the image includes a corrected Android 12
shared-memory library that adds the memfd size seals required by Chrome 158.
See `apps/README.md` for the fix and verification details. Older exported image
archives do not include this fix; use the current local image or rebuild it.

Create requires a valid saved proxy configuration. Both GUI Start and `phone.cmd`
require a successful SOCKS5 connectivity test before opening the phone. This is
a launch requirement, not continuous enforcement or a network kill switch.
Credentials remain in the local `proxy/config.json`, outside image builds and Git.
Proxy server addresses may be IPv4 or hostnames resolving to IPv4.

Actions run in a separate process to keep the GUI responsive. The panel shows a
short status message with no log box; diagnostic files are under
`%LOCALAPPDATA%\RedroidB12\logs`.
The device table shows **Name**, **Type**, the saved **Proxy** endpoint and **Status** for
saved devices and discovered existing Android containers. The proxy sidecar belongs to the
phone and is not a separate device. Refresh status reloads the table, as do
Create, Start, Shutdown, and Delete. Status shows Running, Stopped or Not created,
and displays in-progress actions such as Starting and Shutting down immediately.
Proxy credentials are never included in the table.
Use the left-hand checkboxes to select multiple devices. **Select all**, the
**All** column header, or **Ctrl+A** selects every row; **Clear selection** or
**Esc** clears the checks. Clicking a checkbox or device name toggles selection;
Shift-click selects a range. Space toggles highlighted rows. Selection remains
available during background status refreshes. Checks survive refreshes. **Selected actions** opens, closes
viewers, shuts down, or deletes the checked devices in sequence. Bulk deletion
requires one confirmation listing the targeted devices; failures are reported
by name while the remaining queued devices are processed. Row actions still
target only their own device.
New profiles and their private proxy settings are stored under `devices/<name>/`.
The existing `redroid-b12` keeps its original data volume and port 5555.
Externally created Android containers are listed but require a saved profile to
use this panel's lifecycle controls; unknown proxies are marked accordingly.

Run `phone.cmd` from this directory (or double-click it). This starts Compose,
connects ADB and opens scrcpy with AAC audio, H.264 at 4 Mbps, no added video
buffer, and a 720x1280 / 320 DPI Android display override. Animations run at 0.5x.
The physical display remains 1080x1920 / 480 DPI; the override reduces app rendering
and encoding work. This host currently uses SwiftShader software rendering.

- `phone.cmd -Quality full`: reset the display override to the original 1080p.
- `phone.cmd -NoAudio`: omit audio streaming entirely.
- Close extra scrcpy windows to avoid duplicate encoding work.

## Phone proxy

The Compose `proxy` service shares Android's network namespace and routes public
traffic through the configured SOCKS5 server. DNS uses HTTPS through that proxy.
Local/private destinations bypass the tunnel so ADB remains accessible.
Credentials are kept in `proxy/config.json`, mounted read-only and excluded from
Git and image builds. Use the GUI to change servers, then click Start to apply.
IPv6 Internet routing is blocked; IPv4 DNS requests use the proxy. UDP connectivity
depends on the SOCKS5 server's UDP support. This configuration
is not a kill switch: if the proxy service is stopped, direct routing can resume.

## Verified local status

Verified on 2026-11-24 with Docker Desktop using
`6.18.58.1-microsoft-standard-WSL2-redroid`:

- Container healthy; `sys.boot_completed=1`; ADB state `device`.
- Android 12/API 31, OPPO PFTM20, and the supplied fingerprint match.
- Physical display 1080x1920 at 480 DPI.
- Native bridge reports `libnb.so`; individual ARM APK compatibility remains untested.
- scrcpy 5.0.1 successfully recorded five seconds with AAC audio enabled.
- Play Store and Google services installed; Google's account sign-in form loads.
  Account login and app downloads require the user's account and remain untested.
- SOCKS5 routing verified with an HTTPS public-IP request from Android's network
  namespace; returned a proxy egress address. DNS resolution succeeded through
  the tunnel. Proxy health checks verify the TUN and policy-routing rule.
- The fast launcher was tested at 720p with AAC. Perceived interaction latency
  still needs user confirmation; this does not add hardware GPU acceleration.

The custom kernel is enabled in `C:\Users\Manh\.wslconfig`. Keep its referenced
`kernel/output` files in place.

## Build and start (PowerShell)

```powershell
cd D:\Android\redroid-b12
docker build -t local/redroid-b12:12-amd64 .
docker compose build
docker compose up -d --wait --wait-timeout 240
docker compose ps
D:\Android\Sdk\platform-tools\adb.exe connect 127.0.0.1:5555
powershell -ExecutionPolicy Bypass -File .\verify.ps1
```

Wait for the container to become healthy before verification. First boot may take
several minutes. ADB is exposed only on this PC. The Docker named volume retains
Android apps/data on a Linux filesystem rather than an NTFS bind mount.

View with scrcpy, if installed:

```powershell
scrcpy -s 127.0.0.1:5555 --window-title "B-12 local test" --max-fps=30 --audio-codec=aac
```

Use `--audio-codec=aac`: this image lacks the Opus encoder scrcpy selects by default.
For video/control only, use `--no-audio` instead.

Stop without deleting app data: `docker compose down`.
Export the Play Store image: `docker save -o redroid-b12-gapps.tar local/redroid-b12:12-gapps`.
Image export excludes the separate Android data volume.

## Host kernel

Initial inspection: Docker Desktop / WSL2, x86_64,
`6.18.58.1-microsoft-standard-WSL2`, with Binder IPC and DMA-BUF heaps disabled.
The stock kernel cannot boot Redroid. `privileged: true` cannot add missing drivers.

The kernel builder uses Microsoft's matching release, adds built-in Binder,
binderfs and system DMA-BUF heaps, retaining BTF debug metadata required by Docker Desktop.
Redroid uses memfd instead of the obsolete ashmem driver.

```powershell
docker build -t local/redroid-wsl-kernel-builder .\kernel
docker run --name redroid-kernel-build --mount type=volume,source=redroid-kernel-work,target=/work --mount "type=bind,source=D:\Android\redroid-b12\kernel\output,target=/output" local/redroid-wsl-kernel-builder
```

Create the output folder before the run. Build artifacts are `bzImage`,
`modules.vhdx`, `kernel.config`, `kernel-release.txt` and `SHA256SUMS`.
After successful build, merge these into `%USERPROFILE%\.wslconfig`:

```ini
[wsl2]
kernel=D:\\Android\\redroid-b12\\kernel\\output\\bzImage
kernelModules=D:\\Android\\redroid-b12\\kernel\\output\\modules.vhdx
```

Quit Docker Desktop, run `wsl --shutdown`, and start Docker Desktop again.
This restarts all WSL sessions. Check the active kernel before starting Android:

```powershell
wsl -d docker-desktop -- uname -r
wsl -d docker-desktop -- cat /proc/filesystems
```

The kernel version should end in `-redroid`, and filesystems should include binder.
Rollback: remove only the `kernel` and `kernelModules` entries added above, then
restart WSL and Docker again to return to the Microsoft-distributed kernel.

## ARM app compatibility

The pinned upstream image includes `libndk_translation.so` / `libnb.so` and advertises
x86 and ARM ABIs. Inspect the native bridge after boot and test your actual APKs;
an advertised ARM ABI alone does not prove translation works. This is still an
x86_64 system, not an emulated Dimensity chipset.

## Google services

`Dockerfile.gapps` layers MindTheGapps Android 12 (`sigma`) x86_64 prebuilts onto
the local base image, including Play Store, Play services, Services Framework,
sync adapters, permission XMLs and supporting framework files. APK JNI libraries
are extracted by `prepare-gapps.py`. This is a prebuilt integration, not a full
AOSP source build or a Google-certified device.

Source: https://gitlab.com/MindTheGapps/vendor_gapps.git
Pinned commit: `f75a18fd21f0ceaa73b3c2c01bdb257aff976f2f`.
The source checkout is `gapps-source`; its sparse paths are `common`,
`x86_64/proprietary/product/priv-app/GmsCore`, and
`x86_64/proprietary/product/priv-app/Phonesky`.
The staging build uses the existing `local/redroid-wsl-kernel-builder` image.

Pre-integration app data backup: `android-data-before-gapps.tar`.
The original `redroid-b12.tar` contains the earlier AOSP-only image.

## References

- https://github.com/remote-android/redroid-doc
- https://github.com/remote-android/redroid-doc/blob/master/deploy/wsl.md
- https://github.com/remote-android/redroid-doc/tree/master/android-builder-docker
- https://github.com/microsoft/WSL2-Linux-Kernel/tree/linux-msft-wsl-6.18.58.1
"# redroid-b12" 
