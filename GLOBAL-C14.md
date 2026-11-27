# Global C-14

Source read over authenticated SSH/ADB on 2026-11-25. The temporary tunnel was
closed after collection. Full results: `global-c14-source.json`.

| Property | Source |
| --- | --- |
| Android / API | 14 / 34 |
| Model | Samsung SM-S906U1 |
| Product / device | g0quew / g0q |
| Display | 1080 x 2340, 450 DPI |
| CPU ABI | arm64-v8a |
| Hardware / platform | qcom / taro |
| Reported security patch | 2026-11-05 |

Fingerprint:
`samsung/g0quew/g0q:14/UP1A.231005.007/S906U1UES7EXK9:user/release-keys`

## Local image

`local/redroid-global-c14:14-gapps`, built using `Dockerfile.c14`.

The Android version, Samsung identity and physical display match the source.
The runtime remains Redroid x86_64, with Redroid HALs rather than Qualcomm
hardware. Security patch properties remain those of the actual Redroid build;
copying the source's reported patch date would not install those patches.
ARM app compatibility is not guaranteed.

Android 14 Google prebuilts: MindTheGapps `upsilon`, commit
`f75de2aa2af5d2662e394d833464e8dda55c9e6e`.
Google services, Play Store, partner setup, feedback and available Google support
apps are integrated. This is not a byte-for-byte copy of the remote Google app
set (for example Gmail, Gboard and Google TTS are not bundled by this source).
Chrome is preinstalled without requiring account sign-in.

Build:
```powershell
docker build -f Dockerfile.c14 -t local/redroid-global-c14:14-gapps .
```

Create a new device in the manager and select **Global C-14**. The manager uses
720 x 1560 / 300 DPI with audio enabled, retaining the source aspect ratio.
The physical display remains 1080 x 2340 / 450 DPI. Existing B-12 devices keep
their profile.

## Verification

Fresh-volume boot completed. `verify-c14.ps1` passed Android release/API,
fingerprint, manufacturer/brand/model/product/device, physical display, installed
Google core packages and Chrome launch with its process still alive after five
seconds. Actual runtime ABI/hardware were confirmed as `x86_64` / `redroid`.
The test used an isolated network: Google sign-in and Internet browsing were not
tested in this run. The crash buffer contained a Bluetooth HAL startup failure;
Bluetooth functionality is not verified. The temporary test container and its
anonymous data volume were removed after verification.
